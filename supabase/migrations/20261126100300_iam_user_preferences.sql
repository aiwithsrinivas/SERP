-- Module: identity · Per-user interface preferences (DATABASE_DESIGN §13 "iam additions", §3.3).
-- The sidebar state (expanded / rail) is remembered per user, not only per browser (DESIGN_DIRECTION §5.1).
-- Further preference columns (mode, accent, density, font size, pinned items) arrive with Appearance.

create table iam.user_preferences (
  user_id       uuid primary key references auth.users (id) on delete cascade,
  sidebar_state text not null default 'expanded' check (sidebar_state in ('expanded', 'rail')),
  created_at    timestamptz not null default now(),
  created_by    uuid references auth.users (id) on delete set null,
  updated_at    timestamptz not null default now(),
  updated_by    uuid references auth.users (id) on delete set null,
  row_version   integer not null default 1,
  deleted_at    timestamptz
);

comment on table iam.user_preferences is 'Interface preferences of one user (no district). Each user reads and writes only their own row.';
comment on column iam.user_preferences.user_id is 'User (auth.users.id).';
comment on column iam.user_preferences.sidebar_state is 'Portal sidebar: expanded (264 px) | rail (72 px icons) (DESIGN_DIRECTION §5.1).';
comment on column iam.user_preferences.created_at is 'When the row was created.';
comment on column iam.user_preferences.created_by is 'auth.users id that created the row.';
comment on column iam.user_preferences.updated_at is 'When the row was last changed.';
comment on column iam.user_preferences.updated_by is 'auth.users id that last changed the row.';
comment on column iam.user_preferences.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column iam.user_preferences.deleted_at is 'Soft-delete time (defaults apply again).';

create trigger user_preferences_10_housekeeping before insert or update on iam.user_preferences
  for each row execute function core.tg_row_housekeeping();
create trigger user_preferences_90_audit after insert or update or delete on iam.user_preferences
  for each row execute function audit.tg_row_change('user_id', '', '');

create function authz.is_self(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_user_id is not null and p_user_id = (select auth.uid());
$$;

comment on function authz.is_self(uuid) is 'True when the row belongs to the signed-in user (own-row tables such as iam.user_preferences).';
revoke execute on function authz.is_self(uuid) from public;
grant execute on function authz.is_self(uuid) to authenticated, service_role;

alter table iam.user_preferences enable row level security;

create policy user_preferences_select on iam.user_preferences for select to authenticated
  using (authz.is_self(user_id));
create policy user_preferences_insert on iam.user_preferences for insert to authenticated
  with check (authz.is_self(user_id));
create policy user_preferences_update on iam.user_preferences for update to authenticated
  using (authz.is_self(user_id))
  with check (authz.is_self(user_id));

grant select, insert, update on iam.user_preferences to authenticated;
grant all on iam.user_preferences to service_role;
