-- Module: institutions · History order when events share a timestamp (follow-up to 20261127100300).
-- audit.events.at is the transaction time (now()), so a record created and edited in the same transaction (an import,
-- a save that writes details, a test) has events with equal timestamps; their order was arbitrary. This replaces
-- inst.record_history (same signature, same rules) so that, within one timestamp, a record's later changes are listed
-- before its creation (newest first, "created" last). No data, table, policy or grant changes.

create or replace function inst.record_history(p_institution_id uuid)
returns table (at timestamptz, entity text, entity_id text, event text, fields text[], actor_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with me as (
    select i.id from inst.institutions i
     where i.id = p_institution_id and authz.can_reach('inst.institution.read', i.district_id, i.geo_path)
  ),
  ents as (
    select 'institution'::text as entity, 'inst.institutions'::text as t, me.id::text as eid from me
    union all select 'registration', 'inst.registrations', r.id::text from inst.registrations r join me on r.institution_id = me.id
    union all select 'details', 'inst.shg_details', s.id::text from inst.shg_details s join me on s.institution_id = me.id
    union all select 'details', 'inst.fpo_details', f.id::text from inst.fpo_details f join me on f.institution_id = me.id
    union all select 'link', 'inst.institution_links', l.id::text from inst.institution_links l join me on l.child_id = me.id or l.parent_id = me.id
  ),
  ev as (
    select x.entity, x.eid, e.at, e.action, e.after, e.actor_user_id,
           array(select k from jsonb_object_keys(coalesce(e.after, '{}'::jsonb)) k
                  where k not in ('updated_at', 'updated_by', 'row_version', 'geo_path', 'verified_by', 'verified_at', 'profile_completeness')
                  order by k) as keys
      from ents x
      join audit.events e on e.entity_type = x.t and e.entity_id = x.eid
     where e.action in ('insert', 'update')
  )
  select ev.at, ev.entity, ev.eid,
         case when ev.action = 'insert' and ev.after ->> 'import_batch_id' is not null then 'imported'
              when ev.action = 'insert' then 'created'
              when ev.after ? 'deleted_at' and ev.after ->> 'deleted_at' is not null then 'deleted'
              when ev.after ? 'trust_level' and ev.after ->> 'trust_level' = 'verified' then 'verified'
              when ev.after ? 'trust_level' and cardinality(ev.keys) = 1 then 'unverified'
              when ev.after ? 'valid_to' and ev.after ->> 'valid_to' is not null then 'closed'
              when ev.after ? 'import_batch_id' then 'imported'
              else 'edited' end,
         case when ev.action = 'insert' then '{}'::text[] else ev.keys end,
         case when ev.actor_user_id = auth.uid() or authz.can_read_profile(ev.actor_user_id)
              then (select p.full_name from iam.profiles p where p.id = ev.actor_user_id) end
    from ev
   where ev.action = 'insert' or cardinality(ev.keys) > 0
   order by ev.at desc, (ev.action = 'insert'), ev.entity, ev.eid
   limit 300;
$$;

comment on function inst.record_history(uuid) is 'Security definer (audit.events has no user grants). Events of one institution, its registrations, details and links (created, imported, edited with field names, verified, unverified, closed, deleted), only when the caller may read the institution (authz.can_reach inst.institution.read). Updates that change only computed columns are left out. Actor names only when the caller may read the profile or is the actor. Latest 300, newest first; within one timestamp (one transaction) changes are listed before the creation.';
