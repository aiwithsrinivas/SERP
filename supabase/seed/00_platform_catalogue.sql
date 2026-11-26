-- GENERATED FILE: do not edit by hand.
-- Regenerate with `pnpm db:seed:gen` (tools/seed-gen). Re-running this seed is safe (idempotent).
-- Platform catalogue: modules, permissions, role templates, role bundles, settings defaults, delegation defaults.
-- Source: supabase/seed/data/{modules,permissions,roles,settings,delegation_policies}.json
set standard_conforming_strings = on;

insert into core.modules (key, name_en, kind, is_core, depends_on, version) values
  ('core', 'Core', 'platform', true, '{}'::text[], '0.1.0'),
  ('geography', 'Geography', 'platform', true, array['core']::text[], '0.1.0'),
  ('identity', 'Identity', 'platform', true, array['core', 'geography']::text[], '0.1.0'),
  ('audit', 'Audit', 'platform', true, array['core']::text[], '0.1.0'),
  ('platform-control', 'Platform control', 'platform', true, array['core', 'identity']::text[], '0.1.0'),
  ('content', 'Public website content', 'public', false, array['core', 'geography', 'identity']::text[], '0.1.0'),
  ('analytics', 'Published figures', 'platform', false, array['core', 'geography']::text[], '0.1.0'),
  ('institutions', 'Institution Registry', 'domain', false, array['core', 'geography', 'identity', 'exchange']::text[], '0.1.0'),
  ('exchange', 'Data Exchange', 'platform', false, array['core', 'identity']::text[], '0.1.0'),
  ('dashboard', 'Dashboards', 'platform', false, array['core', 'identity']::text[], '0.1.0'),
  ('programmes', 'Programmes and aggregate figures', 'domain', false, array['core', 'geography', 'identity']::text[], '0.1.0')
on conflict (key) do update
  set name_en = excluded.name_en, kind = excluded.kind, is_core = excluded.is_core,
      depends_on = excluded.depends_on, version = excluded.version
  where (core.modules.name_en, core.modules.kind, core.modules.is_core, core.modules.depends_on, core.modules.version)
        is distinct from (excluded.name_en, excluded.kind, excluded.is_core, excluded.depends_on, excluded.version);

insert into iam.permissions (code, module_key, action, description) values
  ('platform.full_control', 'platform-control', 'admin', 'Platform Super Admin: every action on every row in every district (CLAUDE.md principle 9). Reserved; never bundled into district roles.'),
  ('platform.delegation.manage', 'platform-control', 'admin', 'Write delegation policies (DATABASE_DESIGN §7.2).'),
  ('platform.module.manage', 'platform-control', 'admin', 'Install, configure and retire modules in the platform registry.'),
  ('platform.permission.manage', 'platform-control', 'admin', 'Create or change permission codes (Super Admin only, PLATFORM_CONTROL §1.3).'),
  ('core.district.read', 'core', 'read', 'See the district record and its domains and enabled modules.'),
  ('core.district.create', 'core', 'create', 'Register a new district.'),
  ('core.district.update', 'core', 'update', 'Change a district''s status, branding, contact block and default language.'),
  ('core.domain.manage', 'core', 'admin', 'Add, activate or disable public-site hostnames of a district.'),
  ('core.module.enable', 'core', 'admin', 'Enable, disable or archive a module for a district (delegated capability module.enable).'),
  ('core.delegation.read', 'platform-control', 'read', 'Read the delegation policies that apply to your tier and districts.'),
  ('geo.unit.read', 'geography', 'read', 'See geography units within your scope (and their parents).'),
  ('geo.unit.create', 'geography', 'create', 'Add geography units (clusters, habitations, missing villages).'),
  ('geo.unit.update', 'geography', 'update', 'Change non-LGD attributes of geography units (e.g. Telugu names); LGD names and codes stay locked.'),
  ('iam.user.read', 'identity', 'read', 'See staff profiles whose assignments fall within your scope.'),
  ('iam.user.invite', 'identity', 'create', 'Invite new staff accounts.'),
  ('iam.user.update', 'identity', 'update', 'Change staff profiles (status, email) within your scope, for users below your level.'),
  ('iam.assignment.read', 'identity', 'read', 'See role assignments within your scope.'),
  ('iam.assignment.manage', 'identity', 'admin', 'Grant, change or end role assignments within your scope, for roles below your level (delegated capability user.manage).'),
  ('iam.role.manage', 'identity', 'admin', 'Create or change roles and their permission bundles (delegated capability role.create).'),
  ('audit.event.read', 'audit', 'read', 'Read the audit log for your districts.'),
  ('content.page.read', 'content', 'read', 'See public-site content of the district in the portal, including drafts (pages, translations, posts, documents, media, offices, people).'),
  ('content.page.create', 'content', 'create', 'Create public-site content as a draft (pages, posts, documents, media, offices, people).'),
  ('content.page.update', 'content', 'update', 'Edit public-site content that is not published, and send it for review.'),
  ('content.page.approve', 'content', 'approve', 'Approve public-site content for publication (OPEN_DECISIONS #15: the PD approves).'),
  ('content.publish', 'content', 'publish', 'Publish approved public-site content, edit published content, or withdraw it (OPEN_DECISIONS #15: the District Admin publishes).'),
  ('analytics.figure.read', 'analytics', 'read', 'See published figures of the district in the portal, including withdrawn ones.'),
  ('analytics.figure.publish', 'analytics', 'publish', 'Publish a verified and approved figure as an immutable snapshot for the public site, or withdraw one with a reason.'),
  ('inst.institution.read', 'institutions', 'read', 'See the district''s community institutions (SHG, VO, CLF, MS, ZS, FPO, FPG) in scope: profiles, registrations, federation links, counts and history.'),
  ('inst.institution.create', 'institutions', 'create', 'Add an institution of the district in scope (reported until verified).'),
  ('inst.institution.update', 'institutions', 'update', 'Edit institutions in scope: profile, place, parent link, counts and registrations. A change sends a verified record back to reported.'),
  ('inst.institution.verify', 'institutions', 'verify', 'Verify an institution record or registration (reported -> verified), never one''s own last change.'),
  ('exchange.import.read', 'exchange', 'read', 'See the district''s import batches in the Data Exchange Centre: files, counts, errors, conflicts and results.'),
  ('exchange.import.run', 'exchange', 'import', 'Upload an approved export file, map its columns, validate, match and decide conflicts (nothing is written to the registry).'),
  ('exchange.import.commit', 'exchange', 'approve', 'Commit a validated batch into the registry, or roll it back while untouched. Above exchange.commit.self_max_rows rows the uploader needs a second person.'),
  ('dashboard.district.view', 'dashboard', 'read', 'Get the District overview dashboard (PD template, ROLE_PERMISSION_MATRIX §5) as the district home. Which dashboard a user gets is chosen by this permission, never by role name.'),
  ('proj.aggregate.read', 'programmes', 'read', 'See aggregate figures (reference, reported and verified) of the district and the state reference figures, with their source and trust level.'),
  ('proj.aggregate.create', 'programmes', 'create', 'Record a reported aggregate figure for the district, with its source (never pre-filled).'),
  ('proj.aggregate.verify', 'programmes', 'verify', 'Verify a reported aggregate figure (reported -> verified). Not your own figure (separation of duties).')
on conflict (code) do update
  set module_key = excluded.module_key, action = excluded.action, description = excluded.description
  where (iam.permissions.module_key, iam.permissions.action, iam.permissions.description)
        is distinct from (excluded.module_key, excluded.action, excluded.description);

-- Role templates (district_id null). Level and bundle are configuration: inserted once, then owned by the Super Admin.
insert into iam.roles (key, district_id, name_en, level, is_system, mfa_required, idle_timeout_minutes) values
  ('platform_super_admin', null, 'Platform Super Admin', 100, true, false, 30),
  ('state_admin', null, 'State Admin', 90, true, false, 30),
  ('project_director', null, 'Project Director', 80, true, false, 30),
  ('district_admin', null, 'District Admin', 70, true, false, 30),
  ('dpm', null, 'District Project Manager', 60, true, false, 120),
  ('module_admin', null, 'Module Admin', 55, true, false, 120),
  ('apm', null, 'Assistant Project Manager', 50, true, false, 120),
  ('district_coordinator', null, 'District Coordinator', 50, true, false, 120),
  ('content_editor', null, 'Public website editor', 40, true, false, 120),
  ('ifc_anchor', null, 'IFC Anchor Person', 30, true, false, 120),
  ('crp', null, 'Community Resource Person', 20, true, false, 120),
  ('partner_user', null, 'Implementing partner user', 15, true, false, 120),
  ('viewer', null, 'Viewer', 10, true, false, 120)
on conflict on constraint roles_key_district_uniq do nothing;

insert into iam.role_permissions (role_id, permission_code)
select r.id, v.permission_code
  from (values
    ('platform_super_admin', 'platform.full_control'),
    ('platform_super_admin', 'platform.delegation.manage'),
    ('platform_super_admin', 'platform.module.manage'),
    ('platform_super_admin', 'platform.permission.manage'),
    ('state_admin', 'core.district.read'),
    ('state_admin', 'core.district.update'),
    ('state_admin', 'core.domain.manage'),
    ('state_admin', 'core.module.enable'),
    ('state_admin', 'core.delegation.read'),
    ('state_admin', 'geo.unit.read'),
    ('state_admin', 'geo.unit.create'),
    ('state_admin', 'geo.unit.update'),
    ('state_admin', 'iam.user.read'),
    ('state_admin', 'iam.user.invite'),
    ('state_admin', 'iam.user.update'),
    ('state_admin', 'iam.assignment.read'),
    ('state_admin', 'iam.assignment.manage'),
    ('state_admin', 'iam.role.manage'),
    ('state_admin', 'audit.event.read'),
    ('state_admin', 'content.page.read'),
    ('state_admin', 'content.page.approve'),
    ('state_admin', 'content.publish'),
    ('state_admin', 'analytics.figure.read'),
    ('state_admin', 'analytics.figure.publish'),
    ('state_admin', 'inst.institution.read'),
    ('state_admin', 'exchange.import.read'),
    ('state_admin', 'exchange.import.run'),
    ('state_admin', 'exchange.import.commit'),
    ('state_admin', 'dashboard.district.view'),
    ('state_admin', 'proj.aggregate.read'),
    ('state_admin', 'proj.aggregate.create'),
    ('state_admin', 'proj.aggregate.verify'),
    ('project_director', 'core.district.read'),
    ('project_director', 'geo.unit.read'),
    ('project_director', 'iam.user.read'),
    ('project_director', 'iam.assignment.read'),
    ('project_director', 'audit.event.read'),
    ('project_director', 'content.page.read'),
    ('project_director', 'content.page.approve'),
    ('project_director', 'analytics.figure.read'),
    ('project_director', 'inst.institution.read'),
    ('project_director', 'inst.institution.verify'),
    ('project_director', 'exchange.import.read'),
    ('project_director', 'exchange.import.commit'),
    ('project_director', 'dashboard.district.view'),
    ('project_director', 'proj.aggregate.read'),
    ('project_director', 'proj.aggregate.verify'),
    ('district_admin', 'core.district.read'),
    ('district_admin', 'core.district.update'),
    ('district_admin', 'core.module.enable'),
    ('district_admin', 'core.delegation.read'),
    ('district_admin', 'geo.unit.read'),
    ('district_admin', 'geo.unit.update'),
    ('district_admin', 'iam.user.read'),
    ('district_admin', 'iam.user.invite'),
    ('district_admin', 'iam.user.update'),
    ('district_admin', 'iam.assignment.read'),
    ('district_admin', 'iam.assignment.manage'),
    ('district_admin', 'iam.role.manage'),
    ('district_admin', 'audit.event.read'),
    ('district_admin', 'content.page.read'),
    ('district_admin', 'content.page.create'),
    ('district_admin', 'content.page.update'),
    ('district_admin', 'content.publish'),
    ('district_admin', 'analytics.figure.read'),
    ('district_admin', 'analytics.figure.publish'),
    ('district_admin', 'inst.institution.read'),
    ('district_admin', 'inst.institution.create'),
    ('district_admin', 'inst.institution.update'),
    ('district_admin', 'exchange.import.read'),
    ('district_admin', 'exchange.import.run'),
    ('district_admin', 'exchange.import.commit'),
    ('district_admin', 'proj.aggregate.read'),
    ('district_admin', 'proj.aggregate.create'),
    ('dpm', 'core.district.read'),
    ('dpm', 'geo.unit.read'),
    ('dpm', 'iam.user.read'),
    ('dpm', 'iam.assignment.read'),
    ('dpm', 'content.page.read'),
    ('dpm', 'content.page.create'),
    ('dpm', 'content.page.update'),
    ('dpm', 'analytics.figure.read'),
    ('dpm', 'inst.institution.read'),
    ('dpm', 'inst.institution.create'),
    ('dpm', 'inst.institution.update'),
    ('dpm', 'inst.institution.verify'),
    ('dpm', 'exchange.import.read'),
    ('dpm', 'exchange.import.run'),
    ('dpm', 'proj.aggregate.read'),
    ('dpm', 'proj.aggregate.create'),
    ('dpm', 'proj.aggregate.verify'),
    ('module_admin', 'core.district.read'),
    ('module_admin', 'geo.unit.read'),
    ('module_admin', 'content.page.read'),
    ('module_admin', 'content.page.create'),
    ('module_admin', 'content.page.update'),
    ('module_admin', 'analytics.figure.read'),
    ('module_admin', 'inst.institution.read'),
    ('module_admin', 'inst.institution.create'),
    ('module_admin', 'inst.institution.update'),
    ('module_admin', 'exchange.import.read'),
    ('module_admin', 'exchange.import.run'),
    ('module_admin', 'proj.aggregate.read'),
    ('module_admin', 'proj.aggregate.create'),
    ('module_admin', 'proj.aggregate.verify'),
    ('apm', 'core.district.read'),
    ('apm', 'geo.unit.read'),
    ('apm', 'iam.user.read'),
    ('apm', 'iam.assignment.read'),
    ('apm', 'content.page.read'),
    ('apm', 'content.page.create'),
    ('apm', 'analytics.figure.read'),
    ('apm', 'inst.institution.read'),
    ('apm', 'inst.institution.create'),
    ('apm', 'inst.institution.update'),
    ('apm', 'inst.institution.verify'),
    ('apm', 'proj.aggregate.read'),
    ('district_coordinator', 'core.district.read'),
    ('district_coordinator', 'geo.unit.read'),
    ('district_coordinator', 'content.page.read'),
    ('district_coordinator', 'content.page.create'),
    ('district_coordinator', 'analytics.figure.read'),
    ('district_coordinator', 'inst.institution.read'),
    ('district_coordinator', 'inst.institution.create'),
    ('district_coordinator', 'inst.institution.update'),
    ('district_coordinator', 'proj.aggregate.read'),
    ('content_editor', 'core.district.read'),
    ('content_editor', 'geo.unit.read'),
    ('content_editor', 'content.page.read'),
    ('content_editor', 'content.page.create'),
    ('content_editor', 'content.page.update'),
    ('content_editor', 'analytics.figure.read'),
    ('ifc_anchor', 'core.district.read'),
    ('ifc_anchor', 'geo.unit.read'),
    ('ifc_anchor', 'content.page.read'),
    ('ifc_anchor', 'content.page.create'),
    ('ifc_anchor', 'inst.institution.read'),
    ('crp', 'core.district.read'),
    ('crp', 'geo.unit.read'),
    ('crp', 'content.page.read'),
    ('crp', 'content.page.create'),
    ('crp', 'inst.institution.read'),
    ('crp', 'inst.institution.create'),
    ('crp', 'inst.institution.update'),
    ('viewer', 'core.district.read'),
    ('viewer', 'geo.unit.read')
  ) as v(role_key, permission_code)
  join iam.roles r on r.key = v.role_key and r.district_id is null
on conflict (role_id, permission_code) do nothing;

-- Platform settings defaults (core.settings, district_id null). Insert-if-missing: the Super Admin owns the values.
insert into core.settings (key, district_id, value, description) values
  ('iam.invitation.ttl_hours', null, '72'::jsonb, 'Hours an invitation link stays valid after it is created (SECURITY_DESIGN §3). Integer 1-720.'),
  ('auth.signin.backoff', null, '{"free_failures":5,"base_seconds":30,"max_seconds":900,"window_minutes":15}'::jsonb, 'Back-off after failed sign-ins in the local stand-in (ADR-22): after free_failures failures within window_minutes the account waits base_seconds, doubling per further failure up to max_seconds. Supabase Auth applies its own per-IP limits ([auth.rate_limit] in supabase/config.toml).'),
  ('auth.reset.ttl_minutes', null, '60'::jsonb, 'Minutes a password-reset link of the local stand-in stays valid (ADR-22). Supabase Auth uses its own link expiry.'),
  ('public_site.enabled', null, 'false'::jsonb, 'Whether the district''s public website is switched on (DATABASE_DESIGN §10.1, ADR-24). Platform default off; a district override switches one site on (seeded for the districts listed in districts.json public_site). Boolean.'),
  ('public_site.helpline', null, '"1902"'::jsonb, 'Helpline number shown on every public page (PUBLIC_WEBSITE_SITEMAP §1-2). The site claims nothing else about it (e.g. toll-free) until confirmed. String of digits.'),
  ('public_site.grievance_url', null, 'null'::jsonb, 'Link to the State grievance portal (PGRS) shown in the Need help band and footer. null until the Platform Super Admin sets the approved URL; the site then says the link is being added. https URL or null.'),
  ('inst.completeness.low_threshold', null, '70'::jsonb, 'Profile completeness (%) below which an institution record counts as incomplete in the Institution Registry overview, lists and data-quality flags (DATABASE_DESIGN §4.5). Integer 0-100.'),
  ('exchange.import.max_rows', null, '5000'::jsonb, 'Most data rows one import file may have (DATABASE_DESIGN §9.1). Integer; the portal never accepts more than 5000.'),
  ('exchange.import.max_bytes', null, '5242880'::jsonb, 'Largest import file in bytes (DATABASE_DESIGN §9.1). Integer; the portal never accepts more than 5 MiB.'),
  ('exchange.commit.self_max_rows', null, '200'::jsonb, 'Separation of duties (ROLE_PERMISSION_MATRIX §4): a batch that writes more rows than this must be committed by someone other than the uploader. Integer.')
on conflict on constraint settings_key_district_uniq do nothing;

insert into core.delegation_policies (capability, grantee_role_id, district_id, effect, limits, reason)
select v.capability, r.id, null, v.effect, v.limits, v.reason
  from (values
    ('district.create', 'state_admin', 'request', '{}'::jsonb, 'PLATFORM_CONTROL §1.3: State Admin may request district creation; the Super Admin creates districts.'),
    ('module.enable', 'state_admin', 'allow', '{}'::jsonb, 'PLATFORM_CONTROL §1.3: State Admin may enable or disable modules for any district.'),
    ('module.enable', 'district_admin', 'request', '{"own_district":true}'::jsonb, 'PLATFORM_CONTROL §1.3: District Admin may request a module for their district.'),
    ('user.manage', 'state_admin', 'allow', '{}'::jsonb, 'PLATFORM_CONTROL §1.3: State Admin manages users in all districts.'),
    ('user.manage', 'district_admin', 'allow', '{"own_district":true,"below_own_level":true}'::jsonb, 'PLATFORM_CONTROL §1.3: District Admin manages users in their own district, roles below their level.'),
    ('role.create', 'state_admin', 'allow', '{"scope":"state_templates"}'::jsonb, 'PLATFORM_CONTROL §1.3: State Admin creates custom state-template roles.'),
    ('role.create', 'district_admin', 'allow', '{"scope":"district_roles","from_held_permissions":true}'::jsonb, 'PLATFORM_CONTROL §1.3: District Admin creates district roles from allowed permissions.')
  ) as v(capability, role_key, effect, limits, reason)
  join iam.roles r on r.key = v.role_key and r.district_id is null
on conflict on constraint delegation_policies_uniq do nothing;

do $$
begin
  if (select count(*) from core.settings where district_id is null and key = any (array['iam.invitation.ttl_hours', 'auth.signin.backoff', 'auth.reset.ttl_minutes', 'public_site.enabled', 'public_site.helpline', 'public_site.grievance_url', 'inst.completeness.low_threshold', 'exchange.import.max_rows', 'exchange.import.max_bytes', 'exchange.commit.self_max_rows']::text[])) <> 10
  then
    raise exception 'seed: platform settings incomplete';
  end if;
  if (select count(*) from core.modules where key = any (array['core', 'geography', 'identity', 'audit', 'platform-control', 'content', 'analytics', 'institutions', 'exchange', 'dashboard', 'programmes']::text[])) <> 11
     or (select count(*) from iam.permissions where code = any (array['platform.full_control', 'platform.delegation.manage', 'platform.module.manage', 'platform.permission.manage', 'core.district.read', 'core.district.create', 'core.district.update', 'core.domain.manage', 'core.module.enable', 'core.delegation.read', 'geo.unit.read', 'geo.unit.create', 'geo.unit.update', 'iam.user.read', 'iam.user.invite', 'iam.user.update', 'iam.assignment.read', 'iam.assignment.manage', 'iam.role.manage', 'audit.event.read', 'content.page.read', 'content.page.create', 'content.page.update', 'content.page.approve', 'content.publish', 'analytics.figure.read', 'analytics.figure.publish', 'inst.institution.read', 'inst.institution.create', 'inst.institution.update', 'inst.institution.verify', 'exchange.import.read', 'exchange.import.run', 'exchange.import.commit', 'dashboard.district.view', 'proj.aggregate.read', 'proj.aggregate.create', 'proj.aggregate.verify']::text[])) <> 38
     or (select count(*) from iam.roles where district_id is null and key = any (array['platform_super_admin', 'state_admin', 'project_director', 'district_admin', 'dpm', 'module_admin', 'apm', 'district_coordinator', 'content_editor', 'ifc_anchor', 'crp', 'partner_user', 'viewer']::text[])) <> 13
  then
    raise exception 'seed: platform catalogue incomplete';
  end if;
end $$;
