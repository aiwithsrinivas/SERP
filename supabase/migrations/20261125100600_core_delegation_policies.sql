-- Module: platform-control (core) · Delegation policies and authz.delegated().
-- DATABASE_DESIGN §7.2; PLATFORM_CONTROL_INTEGRATIONS_AI §1.3; ADR-11.
-- A platform table, not a district-owned business table: district_id is optional and it has no geo_path.

create table core.delegation_policies (
  id              uuid primary key default gen_random_uuid(),
  capability      text not null check (capability ~ '^[a-z][a-z0-9_.:-]*$'),
  grantee_role_id uuid not null references iam.roles (id),
  district_id     uuid references core.districts (id),
  effect          text not null check (effect in ('allow', 'request', 'deny')),
  limits          jsonb not null default '{}'::jsonb check (jsonb_typeof(limits) = 'object'),
  valid_from      date,
  valid_to        date,
  reason          text,
  created_at      timestamptz not null default now(),
  created_by      uuid references auth.users (id) on delete set null,
  updated_at      timestamptz not null default now(),
  updated_by      uuid references auth.users (id) on delete set null,
  row_version     integer not null default 1,
  deleted_at      timestamptz,
  constraint delegation_policies_uniq unique nulls not distinct (capability, grantee_role_id, district_id),
  constraint delegation_policies_valid_range check (valid_to is null or valid_from is null or valid_to >= valid_from)
);

comment on table core.delegation_policies is 'What the Platform Super Admin has delegated to other roles (DATABASE_DESIGN §7.2). A delegable action needs both the role permission and an allow row here. Written only by the Super Admin.';
comment on column core.delegation_policies.id is 'Policy id.';
comment on column core.delegation_policies.capability is 'Delegable capability declared in a module manifest, e.g. user.manage, module.enable, role.create.';
comment on column core.delegation_policies.grantee_role_id is 'Role receiving the power (iam.roles.id) — a role id, never a role name in code.';
comment on column core.delegation_policies.district_id is 'null = applies in every district; a value = district-specific exception that wins over the all-district row.';
comment on column core.delegation_policies.effect is 'allow | request (may draft; the Super Admin approves) | deny.';
comment on column core.delegation_policies.limits is 'Narrows an allow, validated against the capability schema in its manifest, e.g. {"fields":[...]} or {"own_district":true}.';
comment on column core.delegation_policies.valid_from is 'First day the row applies (inclusive); null = no start limit.';
comment on column core.delegation_policies.valid_to is 'Day the row stops applying (exclusive); null = open-ended. Expired rows are ignored.';
comment on column core.delegation_policies.reason is 'Why the delegation exists or changed.';
comment on column core.delegation_policies.created_at is 'When the row was created.';
comment on column core.delegation_policies.created_by is 'auth.users id that created the row; null for system processes.';
comment on column core.delegation_policies.updated_at is 'When the row was last changed.';
comment on column core.delegation_policies.updated_by is 'auth.users id that last changed the row; null for system processes.';
comment on column core.delegation_policies.row_version is 'Optimistic-locking counter, incremented on every update.';
comment on column core.delegation_policies.deleted_at is 'Soft-delete time; a deleted row delegates nothing.';

create index delegation_policies_capability_idx on core.delegation_policies (capability, grantee_role_id);
create index delegation_policies_district_idx on core.delegation_policies (district_id);

create trigger delegation_policies_10_housekeeping before insert or update on core.delegation_policies
  for each row execute function core.tg_row_housekeeping();
create trigger delegation_policies_90_audit after insert or update or delete on core.delegation_policies
  for each row execute function audit.tg_row_change('id', 'district_id', '');

-- authz.delegated(capability, district_id) — DATABASE_DESIGN §7.2 "How a check works":
--   1. the Super Admin is always allowed;
--   3. per role, the district-specific row wins over the all-district row; no row = not delegated;
--   4. only effect = allow passes (request and deny do not);
--   6. expired rows are ignored.
-- Rule 2 (permission AND delegation) is applied by the policies, which call authz.can() as well.
create function authz.delegated(p_capability text, p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select authz.has_full_control() or coalesce((
    select bool_or(x.effect = 'allow')
      from (
        select distinct on (d.grantee_role_id) d.effect
          from core.delegation_policies d
         where d.capability = p_capability
           and d.deleted_at is null
           and (d.district_id is null or d.district_id = p_district_id)
           and (d.valid_from is null or d.valid_from <= current_date)
           and (d.valid_to is null or d.valid_to > current_date)
           and d.grantee_role_id in (
                 select a.role_id
                   from iam.user_assignments a
                  where a.user_id = (select auth.uid())
                    and a.deleted_at is null
                    and a.valid_from <= current_date
                    and (a.valid_to is null or a.valid_to > current_date)
                    and (a.district_id is null or a.district_id = p_district_id)
               )
         order by d.grantee_role_id, (d.district_id is not null) desc
      ) x
  ), false);
$$;

comment on function authz.delegated(text, uuid) is 'True when one of the signed-in user''s roles has an effective allow for the capability in the district (district row wins over the all-district row). Super Admin always true.';

revoke execute on function authz.delegated(text, uuid) from public;
grant execute on function authz.delegated(text, uuid) to authenticated, service_role;

-- Read access: administrators see the rows for every district (district_id null) when they hold
-- core.delegation.read anywhere, and a district's exceptions only inside that district.
create function authz.can_read_delegation(p_district_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when p_district_id is null then authz.can_anywhere('core.delegation.read')
           else authz.can_reach('core.delegation.read', p_district_id, null)
         end;
$$;

comment on function authz.can_read_delegation(uuid) is 'Read rule for core.delegation_policies: all-district rows for any holder of core.delegation.read; district exceptions only within that district.';
revoke execute on function authz.can_read_delegation(uuid) from public;
grant execute on function authz.can_read_delegation(uuid) to authenticated, service_role;

alter table core.delegation_policies enable row level security;

create policy delegation_policies_select on core.delegation_policies for select to authenticated
  using (authz.can_read_delegation(district_id));
create policy delegation_policies_insert on core.delegation_policies for insert to authenticated
  with check (authz.can('platform.delegation.manage', null, null));
create policy delegation_policies_update on core.delegation_policies for update to authenticated
  using (authz.can('platform.delegation.manage', null, null))
  with check (authz.can('platform.delegation.manage', null, null));

grant select, insert, update on core.delegation_policies to authenticated;
grant all on core.delegation_policies to service_role;
