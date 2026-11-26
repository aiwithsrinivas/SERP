-- Module: content · Workflow triggers, version 2, for the Website Manager (DATABASE_DESIGN §10.2).
-- Additive: replaces two trigger functions of 20261126200000_content_public_site.sql with stricter versions. No table,
-- column, policy or grant changes. Rules added:
--   1. An APPROVED item cannot be changed while it stays approved: an edit must send it back to draft or review first,
--      so text can never change between the PD's approval and publication.
--   2. When the status changes, the approval and publication stamps are restored from the old row before the new stamp
--      is written (a client can never write them); moving back to draft or in_review clears the approval stamp.
--   3. The text of an approved page (content.page_translations) cannot be changed or added to either.

create or replace function content.tg_workflow_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_ignore  text[] := array['status', 'approved_by', 'approved_at', 'published_by', 'published_at', 'trust_level',
                            'created_at', 'created_by', 'updated_at', 'updated_by', 'row_version'];
  v_changed boolean;
begin
  if tg_op = 'INSERT' then
    if v_uid is not null and new.status not in ('draft', 'in_review') then
      raise exception using errcode = '42501', message = 'content: a new item starts as draft or in_review';
    end if;
    if v_uid is not null then
      new.approved_by := null; new.approved_at := null; new.published_by := null; new.published_at := null;
    end if;
  else
    v_changed := (to_jsonb(new) - v_ignore) is distinct from (to_jsonb(old) - v_ignore);
    if v_uid is not null then
      if v_changed then
        if old.status = 'published' then
          if not authz.can('content.publish', new.district_id, new.geo_path) then
            raise exception using errcode = '42501', message = 'content: changing a published item needs content.publish';
          end if;
        elsif not authz.can('content.page.update', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'content: changing an item needs content.page.update';
        end if;
        if old.status = 'approved' and new.status = 'approved' then
          raise exception using errcode = '42501', message = 'content: an approved item cannot be changed; send it back to draft first';
        end if;
      end if;
      if new.status is distinct from old.status then
        if new.status = 'approved' and not authz.can('content.page.approve', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'content: approving needs content.page.approve';
        elsif new.status = 'published' then
          if not authz.can('content.publish', new.district_id, new.geo_path) then
            raise exception using errcode = '42501', message = 'content: publishing needs content.publish';
          elsif old.status <> 'approved' then
            raise exception using errcode = '42501', message = 'content: only an approved item can be published';
          end if;
        elsif new.status = 'withdrawn' and not authz.can('content.publish', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'content: withdrawing needs content.publish';
        elsif new.status in ('draft', 'in_review') and old.status in ('published', 'withdrawn')
              and not authz.can('content.publish', new.district_id, new.geo_path) then
          raise exception using errcode = '42501', message = 'content: reopening a published or withdrawn item needs content.publish';
        end if;
      end if;
    end if;
    -- Approval and publication stamps are written here only, never by the client.
    new.approved_by := old.approved_by; new.approved_at := old.approved_at;
    new.published_by := old.published_by; new.published_at := old.published_at;
    if new.status is distinct from old.status and new.status in ('draft', 'in_review') then
      new.approved_by := null; new.approved_at := null;
    end if;
  end if;

  if tg_op = 'INSERT' or new.status is distinct from old.status then
    if new.status = 'approved' then
      new.approved_by := v_uid; new.approved_at := now();
    elsif new.status = 'published' then
      new.published_by := v_uid; new.published_at := now();
    end if;
  end if;

  new.trust_level := case
    when new.status = 'published' then 'published'::core.trust_level
    when new.status = 'approved' then 'approved'::core.trust_level
    when new.trust_level in ('approved', 'published') then 'reported'::core.trust_level
    else new.trust_level
  end;
  return new;
end;
$$;

comment on function content.tg_workflow_guard() is 'BEFORE INSERT/UPDATE on content tables (v2, DATABASE_DESIGN §10.2): users insert draft/in_review only; approved needs content.page.approve; published needs content.publish and an approved row; withdrawn and reopening need content.publish; edits need content.page.update (content.publish on published rows); an approved row cannot be edited while it stays approved. Stamps approved_*/published_* only from the session (restored from the old row otherwise; cleared approval on a move back to draft/in_review); trust_level follows the status.';
revoke execute on function content.tg_workflow_guard() from public;

create or replace function content.tg_translation_inherit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_page content.pages%rowtype;
begin
  if tg_op = 'UPDATE' and new.page_id is distinct from old.page_id then
    raise exception using errcode = '42501', message = 'translation: the page of a translation is fixed';
  end if;
  select * into v_page from content.pages p where p.id = new.page_id;
  if not found then
    raise exception using errcode = '23503', message = 'translation: page not found';
  end if;
  new.district_id := v_page.district_id;
  new.geo_unit_id := v_page.geo_unit_id;
  new.trust_level := v_page.trust_level;
  if auth.uid() is not null and v_page.status in ('published', 'withdrawn')
     and not authz.can('content.publish', v_page.district_id, v_page.geo_path) then
    raise exception using errcode = '42501', message = 'translation: changing the text of a published page needs content.publish';
  end if;
  if auth.uid() is not null and v_page.status = 'approved' then
    raise exception using errcode = '42501', message = 'translation: the text of an approved page cannot be changed; send the page back to draft first';
  end if;
  return new;
end;
$$;

comment on function content.tg_translation_inherit() is 'BEFORE INSERT/UPDATE on content.page_translations (v2, DATABASE_DESIGN §10.2): copies district, geography and trust level from the page; the page is fixed; editing the text of a published or withdrawn page needs content.publish; the text of an approved page cannot be changed.';
revoke execute on function content.tg_translation_inherit() from public;
