import { createHash } from 'node:crypto';
import { sqlString } from '@serp/seed-gen';
import { ago, at, type Block, D, id, M, ROOT, SAMPLE_NOTE } from './block.ts';
import type { Inst } from './load.ts';
import { jsonb, pad, raw, type Raw, type Val } from './sql.ts';

/**
 * Wave 3 part of a district block (OPEN_DECISIONS #410-#419): tasks with reminders, escalations and watchers, two disabled
 * "Demo template (sample)" task templates, field visits and reports on the two sample forms in every workflow state with an
 * IFC consolidation, the device sync log, a second committed import batch (women entrepreneurs) and, in full-scope
 * districts only, sample products.
 *
 * People: only users who already hold a current role in the district, looked up at run time by PERMISSION (never by role
 * name; never created). Owner decision 28-Nov-2026: demo TASKS name no person by default (permission-group owners, no
 * watcher, escalations without a target, record_status inactive so the daily job ignores them); serp.demo_assign_staff = on
 * (local stack SERP_LOCAL_DEMO_ASSIGN=1, tests) gives them person owners as before. Field reports, visits and sync rows
 * need a real person and are skipped where none exists (a notice says so). The loader never acts as a person: reviews are system steps
 * (reviewed_by null), the audit trail shows no actor, and the report history written by the trigger is replaced by a
 * tagged history whose review entries have no actor (#413).
 */

interface Person {
  /** PL/pgSQL variable holding the user id (null when nobody fits). */
  v: string;
  /** Variable holding the place of their work (a current unit of the district). */
  unit: string;
  /** Group owner used when nobody fits: the permission that selected the person. */
  group: string;
}

const LEAD: Person = { v: 'v_p_lead', unit: 'v_root', group: 'work.escalation.receive' };
const FIELD: Person = { v: 'v_p_field', unit: 'v_p_field_unit', group: 'work.escalation.receive' };
const HEAD: Person = { v: 'v_p_head', unit: 'v_root', group: 'work.escalation.top' };
const CRP: Person = { v: 'v_p_crp', unit: 'v_p_crp_unit', group: 'field.report.create' };
const AUTHOR: Person = { v: 'v_p_author', unit: 'v_p_author_unit', group: 'field.report.create' };

const NOTE_FORM = 'field.visit_note_sample';
const IFC_FORM = 'field.ifc_summary_sample';

/** Declarations added to the district block. */
export const WAVE3_DECLARE = `  v_p_lead        uuid;
  v_p_field       uuid;
  v_p_field_unit  uuid;
  v_p_head        uuid;
  v_p_crp         uuid;
  v_p_crp_unit    uuid;
  v_p_author      uuid;
  v_p_author_unit uuid;
  v_fv_note       uuid;
  v_fv_note_def   jsonb;
  v_fv_ifc        uuid;
  v_fv_ifc_def    jsonb;
  v_ms_task       uuid;
  v_cats          text[];
  v_stale         integer;
  v_pm            date := (date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month')::date;
  v_pm_end        date := (date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 day')::date;
  v_cm            date := date_trunc('month', now() at time zone 'Asia/Kolkata')::date;
  -- Owner decision 28-Nov-2026 (#411): demo tasks name no person unless serp.demo_assign_staff = on (local stack and tests only).
  v_assign        boolean := coalesce(current_setting('serp.demo_assign_staff', true), '') = 'on';
  v_rec_as        integer;
  v_rec_tasks     integer;
`;

interface PickOptions {
  unitVar?: string;
  /** true = only a district-wide assignment; false = only a scoped one; undefined = either. */
  districtWide?: boolean;
  /** Prefer (desc) or avoid (asc) holders of this permission as well. */
  prefer?: { permission: string; first: boolean };
  /** The person must use My tasks (work.task.mine), so they can own and watch tasks. */
  tasks?: boolean;
}

/** One person by permission among the district's current assignments (first by assignment date), never created. */
function pick(target: string, permission: string, o: PickOptions): string {
  const has = (p: string, role = 'a.role_id') =>
    `exists (select 1 from iam.role_permissions q where q.role_id = ${role} and q.deleted_at is null and q.permission_code = ${sqlString(p)})`;
  const order = [o.prefer ? `${has(o.prefer.permission)} ${o.prefer.first ? 'desc' : 'asc'}` : null, 'a.created_at', 'a.user_id'].filter(Boolean).join(', ');
  return `  select a.user_id${o.unitVar ? ', a.scope_geo_unit_id' : ''} into ${target}${o.unitVar ? `, ${o.unitVar}` : ''}
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = ${sqlString(permission)}
    join iam.profiles pf on pf.id = a.user_id and pf.status <> 'suspended' and pf.deleted_at is null
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)${
     o.districtWide === true ? '\n     and a.scope_geo_unit_id is null' : o.districtWide === false ? '\n     and a.scope_geo_unit_id is not null' : ''}${
     o.tasks ? `\n     and work.holds(a.user_id, 'work.task.mine', v_d, null)` : ''}
   order by ${order}
   limit 1;${o.unitVar ? `
  if ${o.unitVar} is null or not exists (select 1 from geo.geo_units g where g.id = ${o.unitVar} and g.district_id = v_d and g.valid_to is null and g.deleted_at is null) then
    ${o.unitVar} := v_m[1];
  end if;` : ''}`;
}

/** Run-time lookups of the Wave 3 part (after the district, its geography and the pack's project people). */
export function wave3Lookups(): string {
  return `  -- Wave 3 people (OPEN_DECISIONS #411): by permission among current assignments, first by assignment date; never created.
  -- Lead: district-wide escalation receiver; field: a scoped one (their place); head: the top of the ladder.
${pick('v_p_lead', 'work.escalation.receive', { districtWide: true, tasks: true })}
${pick('v_p_field', 'work.escalation.receive', { districtWide: false, tasks: true, unitVar: 'v_p_field_unit' })}
${pick('v_p_head', 'work.escalation.top', { tasks: true })}
  -- Field staff: a report sender who cannot read others' reports (a CRP-like person) and, for the sample reports, a sender
  -- who can read reports too (so the recorded reporter can open them: the loader, not a person, is the submissions' creator).
${pick('v_p_crp', 'field.report.create', { prefer: { permission: 'field.report.read', first: false }, tasks: true, unitVar: 'v_p_crp_unit' })}
${pick('v_p_author', 'field.report.create', { prefer: { permission: 'field.report.read', first: true }, tasks: true, unitVar: 'v_p_author_unit' })}
  -- The two sample forms (latest published versions); answers are checked against them before anything is written.
  select v.id, v.definition into v_fv_note, v_fv_note_def from config.form_versions v
   where v.form_key = ${sqlString(NOTE_FORM)} and v.status = 'published' and v.deleted_at is null order by v.version desc limit 1;
  select v.id, v.definition into v_fv_ifc, v_fv_ifc_def from config.form_versions v
   where v.form_key = ${sqlString(IFC_FORM)} and v.status = 'published' and v.deleted_at is null order by v.version desc limit 1;
  v_stale := field.sync_stale_hours(v_d);
  v_cats := content.product_category_keys(v_d);`;
}

const who = (p: Person) => raw(p.v);
/** Owner columns: the person, or the permission group when nobody fits (one owner per task). */
/**
 * Owner columns: by default the permission GROUP (owner decision 28-Nov-2026: demo tasks name no real person); with
 * serp.demo_assign_staff = on (local stack / tests) the person, else still the group (one owner per task).
 */
const owner = (p: Person) => ({
  owner_user_id: raw(`case when v_assign then ${p.v} end`),
  owner_permission: raw(`case when v_assign and ${p.v} is not null then null else ${sqlString(p.group)} end`),
});
/** Targets of a demo escalation: nobody by default (the schema has no group target; logged with no target, as the ladder does when nobody resolves). */
const targetsOf = (ps: Person[]) => raw(`case when v_assign then ${uuids(ps.map((t) => t.v)).sql} else '{}'::uuid[] end`);
const inDays = (n: number) => raw(`(v_today + ${n})`);
/** Minutes before the load (keeps a history in order inside one transaction, where now() is constant). */
const minutesAgo = (n: number) => raw(`(now() - interval '${n} minutes')`);
const hoursAgo = (n: number | string) => raw(`(now() - make_interval(hours => ${n}))`);
const uuids = (vars: string[]) => raw(`array_remove(array[${vars.join(', ')}]::uuid[], null)`);

// ---------------------------------------------------------------------------------------------
// Tasks, templates, watchers, reminders, escalations
// ---------------------------------------------------------------------------------------------
interface TaskPlan {
  n: number;
  who: Person;
  place: Raw;
  due: number;
  status: 'open' | 'in_progress' | 'blocked' | 'done' | 'cancelled';
  en: string;
  te: string;
  priority?: 'low' | 'normal' | 'high' | 'urgent';
  project?: string;
  form?: string;
  blocked?: string;
  note?: string;
  waits?: number;
  checklist?: { text: string; done: boolean }[];
  doneDaysAgo?: number;
}

export interface TaskIds {
  [n: number]: string;
}

export function tasks(b: Block): TaskIds {
  const prj = (k: string) => b.id(k);
  b.comment('Tasks (work.*): owners and watchers are people who already hold a role in the district (by permission), else the permission group.');
  b.sql(`  if not v_assign then
    raise notice 'demo: tasks of district % are owned by permission groups (no person, no watcher, escalations without a target); serp.demo_assign_staff is off', v_dcode;
  elsif v_p_lead is null or v_p_field is null or v_p_head is null or v_p_crp is null or v_p_author is null then
    raise notice 'demo: district % has no holder for some task owners (lead %, field %, head %, field staff %, report sender %); those tasks are owned by the permission group',
      v_dcode, v_p_lead is not null, v_p_field is not null, v_p_head is not null, v_p_crp is not null, v_p_author is not null;
  end if;`);

  b.comment('Two "Demo template (sample)" templates, DISABLED: an enabled one would make the daily job (pg_cron work-run-due) create untagged tasks for real staff (#412).');
  const tpl = [
    { code: 'demo.monthly_visit_sample', en: 'Demo template (sample): monthly SHG visit note', te: 'డెమో టెంప్లేట్ (నమూనా): నెలవారీ SHG సందర్శన నోట్',
      rec: { freq: 'monthly', day: 25 }, lead: 10, rule: { kind: 'each_holder', permission: 'field.report.create' }, form: NOTE_FORM, place: M(1) },
    { code: 'demo.weekly_review_sample', en: 'Demo template (sample): weekly review of sent reports', te: 'డెమో టెంప్లేట్ (నమూనా): పంపిన నివేదికల వారపు సమీక్ష',
      rec: { freq: 'weekly', weekday: 5 }, lead: 3, rule: { kind: 'group', permission: 'field.report.verify' }, form: null, place: ROOT },
  ];
  tpl.forEach((t, i) => {
    b.row('tasks', 'work.task_templates', `task:template:${pad(i + 1, 2)}`, {
      district_id: D, geo_unit_id: t.place, code: t.code, title_en: t.en, title_te: t.te,
      description_en: `${SAMPLE_NOTE}: a configuration example of the demo pack, kept switched off.`, description_te: null,
      recurrence: jsonb(t.rec), lead_days: t.lead, owner_rule: jsonb(t.rule), form_key: t.form, priority: 'normal', reminder_before_days: null,
      enabled: false, valid_from: null, valid_to: null, is_example: false, note_en: `${SAMPLE_NOTE} (demo pack). Not an official reporting calendar.`,
    }, `not exists (select 1 from work.task_templates y where y.district_id = v_d and y.code = ${sqlString(t.code)} and y.deleted_at is null)`);
  });

  const unit = (p: Person) => raw(p.unit);
  const plans: TaskPlan[] = [
    { n: 1, who: LEAD, place: ROOT, due: 0, status: 'open', priority: 'high', project: 'prj:01', en: 'Check the installation of the demo processing unit (sample)', te: 'డెమో ప్రాసెసింగ్ యూనిట్ ఏర్పాటు తనిఖీ (నమూనా)' },
    { n: 2, who: LEAD, place: ROOT, due: 3, status: 'in_progress', project: 'prj:ent', en: 'Follow up the demo enterprise credit applications (sample)', te: 'డెమో సంస్థల రుణ దరఖాస్తుల పర్యవేక్షణ (నమూనా)' },
    { n: 3, who: LEAD, place: ROOT, due: 5, status: 'blocked', blocked: 'Waiting for a sample statement from the bank (demo).', en: 'Reconcile the demo fund release (sample)', te: 'డెమో నిధుల విడుదల సరిపోల్చడం (నమూనా)' },
    { n: 4, who: LEAD, place: ROOT, due: -4, status: 'open', priority: 'high', en: 'Send the demo monthly progress note (sample)', te: 'డెమో నెలవారీ పురోగతి నోట్ పంపడం (నమూనా)' },
    { n: 5, who: LEAD, place: ROOT, due: -3, status: 'done', note: 'Done (sample).', doneDaysAgo: 2, en: 'Share the demo meeting minutes (sample)', te: 'డెమో సమావేశ వివరాలు పంచుకోవడం (నమూనా)' },
    { n: 6, who: LEAD, place: ROOT, due: 2, status: 'cancelled', note: 'Cancelled: a duplicate sample task (demo).', en: 'Collect the demo attendance sheet (sample)', te: 'డెమో హాజరు పట్టిక సేకరణ (నమూనా)' },
    { n: 7, who: FIELD, place: unit(FIELD), due: -2, status: 'open', en: 'Verify the demo SHG grading list (sample)', te: 'డెమో SHG గ్రేడింగ్ జాబితా ధృవీకరణ (నమూనా)' },
    { n: 8, who: FIELD, place: unit(FIELD), due: 0, status: 'in_progress', en: 'Plan the demo village visits for the week (sample)', te: 'ఈ వారం డెమో గ్రామ సందర్శనల ప్రణాళిక (నమూనా)',
      checklist: [{ text: 'Sample step one (demo)', done: true }, { text: 'Sample step two (demo)', done: false }] },
    { n: 9, who: FIELD, place: unit(FIELD), due: 6, status: 'open', en: 'Review the demo VO books of accounts (sample)', te: 'డెమో VO ఖాతా పుస్తకాల సమీక్ష (నమూనా)' },
    { n: 10, who: FIELD, place: unit(FIELD), due: 20, status: 'open', waits: 8, en: 'Hold the demo follow-up meeting (sample)', te: 'డెమో తదుపరి సమావేశం నిర్వహణ (నమూనా)' },
    { n: 11, who: FIELD, place: unit(FIELD), due: -9, status: 'blocked', blocked: 'The sample hall is not available (demo).', en: 'Hold the demo mandal review meeting (sample)', te: 'డెమో మండల సమీక్ష సమావేశం (నమూనా)' },
    { n: 12, who: HEAD, place: ROOT, due: 2, status: 'open', priority: 'high', en: 'Approve the demo quarterly plan (sample)', te: 'డెమో త్రైమాసిక ప్రణాళిక ఆమోదం (నమూనా)' },
    { n: 13, who: CRP, place: unit(CRP), due: 4, status: 'open', form: NOTE_FORM, en: 'Send the demo field visit note (sample)', te: 'డెమో క్షేత్ర సందర్శన నోట్ పంపడం (నమూనా)' },
    { n: 14, who: AUTHOR, place: unit(AUTHOR), due: -5, status: 'open', form: NOTE_FORM, en: 'Send last month\'s demo visit note (sample)', te: 'గత నెల డెమో సందర్శన నోట్ పంపడం (నమూనా)' },
    { n: 15, who: CRP, place: unit(CRP), due: 0, status: 'open', en: 'Collect the demo group meeting count (sample)', te: 'డెమో సంఘ సమావేశాల సంఖ్య సేకరణ (నమూనా)' },
    { n: 16, who: AUTHOR, place: unit(AUTHOR), due: 5, status: 'open', form: IFC_FORM, en: 'Send the demo IFC monthly summary (sample)', te: 'డెమో IFC నెలవారీ సారాంశం పంపడం (నమూనా)' },
  ];
  const ids: TaskIds = {};
  for (const p of plans) {
    const k = `task:${pad(p.n, 2)}`;
    const guards = [p.project ? `exists (select 1 from proj.projects y where y.id = '${prj(p.project)}'::uuid)` : null,
      p.waits ? `exists (select 1 from work.tasks y where y.id = '${ids[p.waits]}'::uuid)` : null].filter(Boolean).join(' and ');
    ids[p.n] = b.row('tasks', 'work.tasks', k, {
      district_id: D, geo_unit_id: p.place, source_type: 'manual', source_id: null, period_key: null, project_id: p.project ? id(prj(p.project)) : null,
      title_en: p.en, title_te: p.te, description: `${SAMPLE_NOTE}. Not a real task.`, ...owner(p.who), due_on: inDays(p.due), letter_due: null,
      priority: p.priority ?? 'normal', status: p.status, blocked_reason: p.blocked ?? null, status_note: p.note ?? null,
      checklist: jsonb(p.checklist ?? []), form_key: p.form ?? null, waits_for_task_id: p.waits ? id(ids[p.waits]!) : null,
      completed_at: p.doneDaysAgo !== undefined ? at(p.doneDaysAgo, 16) : null, completed_by: null,
      // inactive = the daily job (work.run_due: reminders, escalation ladder) ignores it; every screen still shows it (#418).
      record_status: 'inactive',
    }, guards || undefined);
  }

  b.comment('A milestone task of a demo project (one open, planned milestone of the storage godown project), owned by its project owner: only with serp.demo_assign_staff = on.');
  b.sql(`  select m.id into v_ms_task from proj.milestones m
   where m.project_id = '${prj('prj:02')}'::uuid and m.deleted_at is null and m.actual_on is null and m.planned_on is not null
   order by m.planned_on, m.code limit 1;`);
  ids[17] = b.row('tasks', 'work.tasks', 'task:17', {
    district_id: D, geo_unit_id: raw(`coalesce((select m.geo_unit_id from proj.milestones m where m.id = v_ms_task), v_root)`), source_type: 'milestone',
    source_id: raw('v_ms_task'), period_key: null, project_id: id(prj('prj:02')), title_en: raw(`(select m.name_en from proj.milestones m where m.id = v_ms_task)`),
    title_te: raw(`(select m.name_te from proj.milestones m where m.id = v_ms_task)`), description: `${SAMPLE_NOTE}: the milestone of a demo project.`,
    owner_user_id: raw('v_owner'), owner_permission: null, due_on: raw(`(select m.planned_on from proj.milestones m where m.id = v_ms_task)`), priority: 'normal', status: 'open',
    record_status: 'inactive',
  }, `v_assign and v_ms_task is not null and v_owner is not null and work.holds(v_owner, 'work.task.mine', v_d, null)
     and not exists (select 1 from work.tasks y where y.source_type = 'milestone' and y.source_id = v_ms_task and y.deleted_at is null)`);

  b.comment('Watchers (people with My tasks in the district): only with serp.demo_assign_staff = on.');
  const watch = (task: number, p: Person, note: string) =>
    b.row('tasks', 'work.task_watchers', `task:${pad(task, 2)}:watcher:${p.v.slice(4)}`, { task_id: id(ids[task]!), user_id: who(p), note, district_id: D },
      `v_assign and ${p.v} is not null and work.holds(${p.v}, 'work.task.mine', v_d, null) and exists (select 1 from work.tasks y where y.id = '${ids[task]}'::uuid)
     and not exists (select 1 from work.task_watchers y where y.task_id = '${ids[task]}'::uuid and y.user_id = ${p.v} and y.deleted_at is null)`);
  watch(1, HEAD, 'Sample watcher (demo).');
  watch(9, LEAD, 'Sample watcher (demo).');
  watch(12, LEAD, 'Sample watcher (demo).');
  watch(7, LEAD, 'Sample watcher (demo).');

  b.comment('Reminders already sent (in-app, to the owner: the group by default) and escalations: without a target by default; with');
  b.comment('serp.demo_assign_staff = on to people of the district, one of them acknowledged.');
  const rem = (task: number, kind: 'before' | 'due' | 'overdue', offset: number, daysAgo: number) =>
    b.row('tasks', 'work.task_reminders', `task:${pad(task, 2)}:reminder:${kind}:${offset}`, {
      task_id: id(ids[task]!), kind, offset_days: offset, on_date: ago(daysAgo), channel: 'inapp', recipient_user_id: null, sent_by: null, note: null, district_id: D,
    }, `exists (select 1 from work.tasks y where y.id = '${ids[task]}'::uuid)
     and not exists (select 1 from work.task_reminders y where y.task_id = '${ids[task]}'::uuid and y.offset_days = ${offset} and y.on_date = v_today - ${daysAgo} and y.channel = 'inapp' and y.kind <> 'manual')`);
  // Task 7: due 2 days ago (offsets 2, 1, 0 before; then daily overdue). Task 4: overdue 4 days. Task 15: due today.
  rem(7, 'before', 2, 4); rem(7, 'before', 1, 3); rem(7, 'due', 0, 2); rem(7, 'overdue', -1, 1); rem(7, 'overdue', -2, 0);
  rem(4, 'overdue', -3, 1); rem(4, 'overdue', -4, 0);
  rem(15, 'before', 1, 1); rem(15, 'due', 0, 0);

  const esc = (task: number, level: number, daysAgo: number, targets: Person[], ack?: { by: Person; daysAgo: number }) =>
    b.row('tasks', 'work.task_escalations', `task:${pad(task, 2)}:escalation:${level}`, {
      task_id: id(ids[task]!), level, on_date: ago(daysAgo), reason: 'overdue', target_user_ids: targetsOf(targets), escalated_by: null,
      note: 'Sample escalation (demo).',
      acknowledged_by: ack ? raw(`case when v_assign and ${ack.by.v} = any (${uuids(targets.map((t) => t.v)).sql}) then ${ack.by.v} end`) : null,
      acknowledged_at: ack ? raw(`case when v_assign and ${ack.by.v} = any (${uuids(targets.map((t) => t.v)).sql}) then ${at(ack.daysAgo, 15).sql} end`) : null,
      ack_note: ack ? raw(`case when v_assign and ${ack.by.v} = any (${uuids(targets.map((t) => t.v)).sql}) then 'Sample acknowledgement (demo): following up.' end`) : null,
      district_id: D,
    }, `exists (select 1 from work.tasks y where y.id = '${ids[task]}'::uuid)
     and not exists (select 1 from work.task_escalations y where y.task_id = '${ids[task]}'::uuid and y.level = ${level})`);
  esc(4, 1, 3, [HEAD], { by: HEAD, daysAgo: 2 });
  esc(7, 1, 1, [LEAD]);
  esc(11, 1, 8, [LEAD]);
  esc(11, 2, 6, [HEAD]);

  return ids;
}

/** The task history (work.task_events) is written by the trigger; tag it as part of its demo task (after the field part, whose report closes a task). */
export function tagTaskHistory(b: Block, ids: TaskIds): void {
  b.comment('The task history (work.task_events) is written by the trigger: tag it as part of its demo task.');
  const list = Object.values(ids).map((x) => `'${x}'::uuid`).join(', ');
  b.sql(`  update work.task_events e set source_system = 'demo', source_record_id = 'demo:${b.lgd}:task_event:' || e.id::text
   where e.task_id in (${list}) and e.source_system is distinct from 'demo';`);
}

// ---------------------------------------------------------------------------------------------
// Field visits and reports (both sample forms), IFC consolidation
// ---------------------------------------------------------------------------------------------
type ReportState = 'draft' | 'submitted' | 'accepted' | 'returned' | 'resubmitted';

interface ReportPlan {
  n: number;
  state: ReportState;
  /** prev = a day of the previous month (accepted reports pulled into the IFC summary); cur = this month, days back. */
  month: 'prev' | 'cur';
  day: number;
  shg: number;
  visit: boolean;
  task?: number;
  answers: Record<string, unknown>;
  followUp?: number;
  v2?: Record<string, unknown>;
  note?: string;
}

const topics = (...t: string[]) => t;
const noteAnswers = (groups: number, members: number, savings: number | null, t: string[], overall: string, follow: boolean): Record<string, unknown> => ({
  meeting_held: true, groups_met: groups, members_present: members, ...(savings === null ? {} : { savings_collected: savings }), topics: t, overall,
  follow_up_needed: follow, note: `${SAMPLE_NOTE} (demo visit note).`,
});

/** jsonb answers; the follow-up date (relative to the load day) is added in SQL. */
function answersSql(a: Record<string, unknown>, followUp?: number): Raw {
  const base = `${sqlString(JSON.stringify(a))}::jsonb`;
  return raw(followUp === undefined ? base : `(${base} || jsonb_build_object('follow_up_by', to_char(v_today + ${followUp}, 'YYYY-MM-DD')))`);
}

export function field(b: Block, inst: { shg: Inst[]; vo: Inst[][]; shgVillage: Map<string, Val> }, ifcs: string[], taskIds: TaskIds): void {
  b.comment('Field visits and reports on the two sample forms (#414). No GPS point (geo.geo_units keeps no centroid); no evidence file.');
  b.sql(`  if v_p_author is null or v_fv_note is null then
    raise notice 'demo: district % has no report sender holding field.report.create (or the sample form is missing): field reports skipped', v_dcode;
  end if;`);
  const day = (month: 'prev' | 'cur', d: number) => raw(month === 'prev' ? `(v_pm + ${d})` : `greatest(v_cm, v_today - ${d})`);
  const pStart = (month: 'prev' | 'cur') => raw(month === 'prev' ? 'v_pm' : 'v_cm');
  const pEnd = (month: 'prev' | 'cur') => raw(month === 'prev' ? 'v_pm_end' : `((v_cm + interval '1 month')::date - 1)`);

  // Visits that go with reports are by the report sender; two more by the field staff member and one joint inspection.
  const visit = (k: string, p: Person, shg: Inst, month: 'prev' | 'cur', d: number, purpose: string, consent: boolean, task?: number) =>
    b.row('field', 'field.visits', k, {
      district_id: D, geo_unit_id: inst.shgVillage.get(shg.id)!, visitor_id: who(p), visited_on: day(month, d), purpose,
      subject_type: 'institution', subject_id: id(shg.id), notes: `${SAMPLE_NOTE} (demo visit).`, location_consent: consent, location_precision: 'none',
      latitude: null, longitude: null, accuracy_m: null, task_id: task ? id(taskIds[task]!) : null, source: consent ? 'field_app' : 'portal', client_uuid: null,
    }, `${p.v} is not null${task ? ` and exists (select 1 from work.tasks y where y.id = '${taskIds[task]}'::uuid)` : ''}`);

  const plans: ReportPlan[] = [
    { n: 1, state: 'accepted', month: 'prev', day: 4, shg: 0, visit: true, answers: noteAnswers(2, 24, 3200, topics('savings_credit', 'bookkeeping'), 'good', false) },
    { n: 2, state: 'accepted', month: 'prev', day: 9, shg: 4, visit: true, answers: noteAnswers(1, 13, 1450.5, topics('livelihoods'), 'needs_attention', true), followUp: 10 },
    { n: 3, state: 'returned', month: 'cur', day: 3, shg: 8, visit: true, answers: noteAnswers(2, 21, null, topics('health_nutrition'), 'good', false),
      note: 'Sample return reason (demo): please add the savings collected.' },
    { n: 4, state: 'resubmitted', month: 'cur', day: 5, shg: 1, visit: false, answers: noteAnswers(1, 11, null, topics('bookkeeping'), 'needs_attention', false),
      note: 'Sample return reason (demo): please add the savings collected.', v2: noteAnswers(1, 11, 980, topics('bookkeeping'), 'needs_attention', false) },
    { n: 5, state: 'submitted', month: 'cur', day: 2, shg: 5, visit: true, answers: noteAnswers(3, 36, 5100, topics('savings_credit', 'livelihoods'), 'good', true), followUp: 14 },
    { n: 6, state: 'draft', month: 'cur', day: 1, shg: 9, visit: false, answers: { meeting_held: true, groups_met: 1 } },
    { n: 7, state: 'accepted', month: 'prev', day: 14, shg: 2, visit: true, task: 14, answers: noteAnswers(1, 12, 2250, topics('other'), 'serious_issue', true), followUp: 3 },
  ];

  const reportIds: string[] = [];
  const accepted: string[] = [];
  const history: { report: string; key: string; steps: { kind: string; version: number; note: string | null; actor: boolean }[] }[] = [];
  for (const p of plans) {
    const k = `field:report:${pad(p.n, 2)}`;
    const shg = inst.shg[p.shg]!;
    const village = inst.shgVillage.get(shg.id)!;
    const final = p.state !== 'draft';
    const visitId = p.visit ? visit(`${k}:visit`, AUTHOR, shg, p.month, p.day, p.n % 2 === 0 ? 'handholding' : 'monitoring', p.n % 3 !== 0) : null;
    const a1 = answersSql(p.answers, p.followUp);
    const sub1 = b.row('field', 'data.form_submissions', `${k}:answers:v1`, {
      form_version_id: raw('v_fv_note'), form_key: NOTE_FORM, form_version: raw('(select v.version from config.form_versions v where v.id = v_fv_note)'),
      district_id: D, geo_unit_id: village, answers: a1, state: final ? 'final' : 'draft', finalized_at: null, previous_id: null, client_uuid: null,
    }, `v_p_author is not null and v_fv_note is not null and config.form_answer_errors(v_fv_note_def, ${a1.sql}, ${final}) = '{}'::jsonb`);
    const rid = b.row('field', 'field.reports', k, {
      district_id: D, geo_unit_id: village, kind: 'field_report', form_key: NOTE_FORM, form_submission_id: id(sub1), version: 1, reporter_id: who(AUTHOR),
      subject_type: 'institution', subject_id: id(shg.id), period_start: pStart(p.month), period_end: pEnd(p.month), status: final ? 'submitted' : 'draft',
      visit_id: visitId ? raw(`(select y.id from field.visits y where y.id = '${visitId}'::uuid)`) : null,
      task_id: p.task ? raw(`(select y.id from work.tasks y where y.id = '${taskIds[p.task]}'::uuid and y.status = 'open')`) : null, source: 'portal', client_uuid: null,
    }, `exists (select 1 from data.form_submissions y where y.id = '${sub1}'::uuid)`);
    reportIds.push(rid);
    const steps: { kind: string; version: number; note: string | null; actor: boolean }[] = [{ kind: final ? 'submitted' : 'created', version: 1, note: null, actor: true }];
    // Reviews are system steps of the loader (reviewed_by null; #413), only on a report written in this run.
    const review = (decision: 'accepted' | 'returned', note: string | null) => {
      b.sql(`  update field.reports set status = '${decision}', review_note = ${note === null ? 'null' : sqlString(note)}
   where id = '${rid}'::uuid and status = 'submitted' and version = 1 and created_at = now();`);
      steps.push({ kind: decision, version: 1, note, actor: false });
    };
    if (p.state === 'accepted') {
      review('accepted', null);
      accepted.push(rid);
    }
    if (p.state === 'returned' || p.state === 'resubmitted') review('returned', p.note!);
    if (p.state === 'resubmitted') {
      const a2 = answersSql(p.v2!);
      const sub2 = b.row('field', 'data.form_submissions', `${k}:answers:v2`, {
        form_version_id: raw('v_fv_note'), form_key: NOTE_FORM, form_version: raw('(select v.version from config.form_versions v where v.id = v_fv_note)'),
        district_id: D, geo_unit_id: village, answers: a2, state: 'final', finalized_at: null, previous_id: id(sub1), client_uuid: null,
      }, `exists (select 1 from field.reports y where y.id = '${rid}'::uuid and y.status = 'returned' and y.form_submission_id = '${sub1}'::uuid)
     and config.form_answer_errors(v_fv_note_def, ${a2.sql}, true) = '{}'::jsonb`);
      b.sql(`  update field.reports set form_submission_id = '${sub2}'::uuid, status = 'submitted'
   where id = '${rid}'::uuid and status = 'returned' and form_submission_id = '${sub1}'::uuid and created_at = now()
     and exists (select 1 from data.form_submissions y where y.id = '${sub2}'::uuid);`);
      steps.push({ kind: 'resubmitted', version: 2, note: null, actor: true });
    }
    history.push({ report: rid, key: k, steps });
  }

  b.comment('IFC consolidation: a draft IFC summary (sample form) about the first demo cluster (full scope) or the first mandal, pulling in the accepted reports of last month.');
  const ifcSub = b.row('field', 'data.form_submissions', 'field:ifc:01:answers:v1', {
    form_version_id: raw('v_fv_ifc'), form_key: IFC_FORM, form_version: raw('(select v.version from config.form_versions v where v.id = v_fv_ifc)'),
    district_id: D, geo_unit_id: M(1), answers: jsonb({ highlights: `${SAMPLE_NOTE}: sample highlights of the month (demo).`, lsc_working: true }), state: 'draft',
    finalized_at: null, previous_id: null, client_uuid: null,
  }, `v_p_author is not null and v_fv_ifc is not null and config.form_answer_errors(v_fv_ifc_def, ${jsonb({ highlights: `${SAMPLE_NOTE}: sample highlights of the month (demo).`, lsc_working: true }).sql}, false) = '{}'::jsonb${
    b.full ? ` and exists (select 1 from ifc.clusters y where y.id = '${ifcs[0]}'::uuid and y.geo_unit_id = v_m[1])` : ''}`);
  const ifcReport = b.row('field', 'field.reports', 'field:ifc:01', {
    district_id: D, geo_unit_id: M(1), kind: 'ifc_consolidated', form_key: IFC_FORM, form_submission_id: id(ifcSub), version: 1, reporter_id: who(AUTHOR),
    subject_type: b.full ? 'ifc_cluster' : null, subject_id: b.full ? id(ifcs[0]!) : null, period_start: raw('v_pm'), period_end: raw('v_pm_end'), status: 'draft',
    visit_id: null, task_id: null, source: 'portal', client_uuid: null,
  }, `exists (select 1 from data.form_submissions y where y.id = '${ifcSub}'::uuid)`);
  reportIds.push(ifcReport);
  history.push({ report: ifcReport, key: 'field:ifc:01', steps: [{ kind: 'created', version: 1, note: null, actor: true }] });
  accepted.forEach((linked, i) => {
    b.row('field', 'field.report_links', `field:ifc:01:link:${pad(i + 1, 2)}`, { report_id: id(ifcReport), linked_report_id: id(linked), district_id: D },
      `exists (select 1 from field.reports y where y.id = '${ifcReport}'::uuid and y.status in ('draft', 'returned'))
     and exists (select 1 from field.reports y where y.id = '${linked}'::uuid and y.status = 'accepted')
     and not exists (select 1 from field.report_links y where y.report_id = '${ifcReport}'::uuid and y.linked_report_id = '${linked}'::uuid and y.deleted_at is null)`);
  });

  b.comment('Report history: the trigger writes it at the load moment with the reporter as the actor of every step, also the');
  b.comment('loader\'s reviews. Replace what this run wrote by a tagged history in order, whose reviews have no actor (system steps).');
  b.sql(`  delete from field.report_events e
   where e.report_id in (${reportIds.map((x) => `'${x}'::uuid`).join(', ')}) and e.created_at = now() and e.source_system is distinct from 'demo';`);
  for (const h of history) {
    h.steps.forEach((s, i) => {
      b.row('field', 'field.report_events', `${h.key}:history:${pad(i + 1, 2)}`, {
        report_id: id(h.report), district_id: D, geo_unit_id: raw(`(select y.geo_unit_id from field.reports y where y.id = '${h.report}'::uuid)`), kind: s.kind,
        version: s.version, note: s.note, actor_id: s.actor ? raw(`(select y.reporter_id from field.reports y where y.id = '${h.report}'::uuid)`) : null,
        occurred_at: minutesAgo((h.steps.length - i) * 20),
      }, `exists (select 1 from field.reports y where y.id = '${h.report}'::uuid and y.created_at = now())`);
    });
  }

  b.comment('Visits without a report: two by the field staff member (one linked to their open form task), a joint inspection by the field supervisor.');
  visit('field:visit:crp:01', CRP, inst.shg[3]!, 'cur', 1, 'handholding', true, 13);
  visit('field:visit:crp:02', CRP, inst.shg[6]!, 'prev', 20, 'verification', false);
  visit('field:visit:apm:01', FIELD, inst.shg[10]!, 'cur', 6, 'joint_inspection', false);
}

// ---------------------------------------------------------------------------------------------
// Device sync log (the Sync monitor): about ten entries over three days, one phone stale
// ---------------------------------------------------------------------------------------------
export function syncLog(b: Block): void {
  b.comment('Device sync log (field.sync_log): three phones of field users; one has not synced for longer than field.sync.stale_hours (#415).');
  const runs: { p: Person; dev: string; at: Raw; kind: string; status: string; msg?: string; details?: Record<string, number>; ref?: string }[] = [
    { p: CRP, dev: 'crp', at: hoursAgo(70), kind: 'field_visit', status: 'applied', ref: 'field:visit:crp:02' },
    { p: CRP, dev: 'crp', at: hoursAgo(70), kind: 'sync_run', status: 'applied', details: { pushed: 1, failed: 0, pending: 0, attention: 0 } },
    { p: CRP, dev: 'crp', at: hoursAgo(26), kind: 'task_done', status: 'duplicate', msg: 'Sample: already recorded on the server (demo).' },
    { p: CRP, dev: 'crp', at: hoursAgo(26), kind: 'sync_run', status: 'applied', details: { pushed: 1, failed: 0, pending: 0, attention: 0 } },
    { p: CRP, dev: 'crp', at: hoursAgo(2), kind: 'field_visit', status: 'conflict', msg: 'Sample conflict: the record changed on the server meanwhile (demo).' },
    { p: CRP, dev: 'crp', at: hoursAgo(2), kind: 'sync_run', status: 'applied', details: { pushed: 1, failed: 0, pending: 1, attention: 1 } },
    { p: AUTHOR, dev: 'author', at: hoursAgo('v_stale + 5'), kind: 'field_report', status: 'applied', ref: 'field:report:05' },
    { p: AUTHOR, dev: 'author', at: hoursAgo('v_stale + 5'), kind: 'proj_event', status: 'rejected', msg: 'Sample refusal: no permission for this project (demo).' },
    { p: AUTHOR, dev: 'author', at: hoursAgo('v_stale + 5'), kind: 'sync_run', status: 'applied', details: { pushed: 2, failed: 1, pending: 2, attention: 1 } },
    { p: FIELD, dev: 'field', at: hoursAgo(5), kind: 'proj_event', status: 'applied' },
    { p: FIELD, dev: 'field', at: hoursAgo(5), kind: 'sync_run', status: 'applied', details: { pushed: 1, failed: 0, pending: 0, attention: 0 } },
  ];
  runs.forEach((r, i) => {
    const k = `sync:${r.dev}:${pad(i + 1, 2)}`;
    b.row('sync', 'field.sync_log', k, {
      district_id: D, geo_unit_id: raw(r.p.unit), user_id: who(r.p), device_id: id(b.id(`sync:device:${r.dev}`)), app_version: 'demo-1.0', kind: r.kind,
      client_uuid: r.kind === 'sync_run' ? null : id(b.id(`${k}:item`)), status: r.status, server_message: r.msg ?? null,
      result_ref: r.ref ? id(b.id(r.ref)) : null, queued_at_device: r.kind === 'sync_run' ? null : raw(`(${r.at.sql} - interval '40 minutes')`),
      attempts: r.kind === 'sync_run' ? null : 1, details: jsonb(r.details ?? {}), received_at: r.at,
    }, `${r.p.v} is not null`);
  });
}

// ---------------------------------------------------------------------------------------------
// Data Exchange: a second committed demo batch on a Wave 3 template (women entrepreneurs, rows on demo units)
// ---------------------------------------------------------------------------------------------
export function exchangeWave3(b: Block): void {
  b.comment('Data Exchange: a committed demo batch on the women-entrepreneurs template (Wave 3), rows pointing at demo enterprise units');
  b.comment('with target_row_version -1, so its rollback is refused like the first one (#416). Allowed in every scope: the units are demo rows.');
  const k = 'exchange:batch:02';
  const sha = createHash('sha256').update(`serp-demo:${b.key(k)}`).digest('hex');
  const headers = ['Enterprise code', 'Mandal', 'Sector', 'Activity', 'Credit (₹)'];
  const mapping = { unit_code: 'Enterprise code', mandal: 'Mandal', sector: 'Sector', activity_en: 'Activity', credit_amount: 'Credit (₹)' };
  const units = [7, 8, 12, 13, 14];
  const batch = b.row('exchange', 'exchange.import_batches', k, {
    district_id: D, template_code: 'proj.women_entrepreneur', external_system: 'district_register', file_name: `demo-sample-women-entrepreneurs-${b.lgd}.csv`,
    file_kind: 'csv', file_sha256: sha, file_bytes: 2048, sheet_name: null, headers: jsonb(headers), mapping: jsonb(mapping), status: 'uploaded',
    row_count: units.length, counts: jsonb({}),
  }, `exists (select 1 from exchange.templates t where t.code = 'proj.women_entrepreneur' and t.record_status = 'active')
     and exists (select 1 from exchange.external_systems s where s.code = 'district_register' and s.record_status = 'active')
     and exists (select 1 from proj.units y where y.id = '${b.id('prj:ent:unit:07')}'::uuid)`);
  units.forEach((u, i) => {
    const unit = b.id(`prj:ent:unit:${pad(u, 2)}`);
    const sel = (col: string) => `(select y.${col} from proj.units y where y.id = '${unit}'::uuid)`;
    const cells = `jsonb_build_object('Enterprise code', ${sel('code')}, 'Mandal', 'Sample mandal (demo)', 'Sector', ${sel('sector_code')}, 'Activity', ${sel('activity_en')}, 'Credit (₹)', 'sample')`;
    b.row('exchange', 'exchange.import_rows', `${k}:row:${pad(i + 1, 3)}`, {
      batch_id: id(batch), district_id: D, geo_unit_id: raw(sel('geo_unit_id')), row_no: i + 1, raw: raw(cells),
      mapped: raw(`jsonb_build_object('unit_code', ${sel('code')}, 'sector', ${sel('sector_code')}, 'activity_en', ${sel('activity_en')})`), errors: jsonb([]),
      match_kind: 'official_code', match_target_id: id(unit), match_row_version: null, match_label: raw(sel('code')), action: 'update',
      committed_action: 'updated', target_id: id(unit), target_row_version: -1,
    }, `exists (select 1 from exchange.import_batches y where y.id = '${batch}'::uuid and y.status = 'uploaded') and exists (select 1 from proj.units y where y.id = '${unit}'::uuid)`);
  });
  b.sql(`  update exchange.import_batches set status = 'validated', counts = '{"update": ${units.length}}'::jsonb where id = '${batch}'::uuid and status = 'uploaded';`);
  b.sql(`  update exchange.import_batches set status = 'committed', counts = '{"update": ${units.length}, "inserted": 0, "updated": ${units.length}, "skipped": 0}'::jsonb where id = '${batch}'::uuid and status = 'validated';`);
}

// ---------------------------------------------------------------------------------------------
// Products (full scope only): drafts across the configured categories; two published only with --with-public
// ---------------------------------------------------------------------------------------------
export function products(b: Block, shg: Inst[]): void {
  b.comment('SHG products (content.products), full scope only: "Demo product — <category> (sample)" drafts across the configured categories');
  b.comment('(public_site.product_categories, read at run time). Two are published only with serp.demo_with_public = on (#417).');
  const catName = (i: number, lang: 'en' | 'te') =>
    `(select e ->> 'name_${lang}' from jsonb_array_elements(case when jsonb_typeof(core.setting('public_site.product_categories', v_d)) = 'array' then core.setting('public_site.product_categories', v_d) else '[]'::jsonb end) e where e ->> 'key' = v_cats[${i}] limit 1)`;
  const plans = [
    { n: 1, price: 180, unit: '500 g jar (sample)', type: 'shg', link: 0 },
    { n: 2, price: 120, unit: '1 kg pack (sample)', type: 'shg', link: null },
    { n: 3, price: null, unit: null, type: 'fpo', link: null },
    { n: 4, price: 90, unit: '200 g pack (sample)', type: 'shg', link: 5 },
    { n: 5, price: null, unit: null, type: 'vo', link: null },
    { n: 6, price: 250, unit: '1 litre bottle (sample)', type: 'fpo', link: null },
    { n: 7, price: null, unit: null, type: 'shg', link: null },
    { n: 8, price: 60, unit: '250 g pack (sample)', type: 'shg', link: null },
  ];
  const ids: string[] = [];
  for (const p of plans) {
    const slug = `demo-sample-product-${pad(p.n, 2)}`;
    ids.push(b.row('products', 'content.products', `product:${pad(p.n, 2)}`, {
      district_id: D, geo_unit_id: null, slug, category: raw(`v_cats[${p.n}]`),
      name_en: raw(`'Demo product — ' || lower(coalesce(${catName(p.n, 'en')}, v_cats[${p.n}])) || ' (sample)'`),
      name_te: raw(`case when ${catName(p.n, 'te')} is not null then 'డెమో ఉత్పత్తి — ' || ${catName(p.n, 'te')} || ' (నమూనా)' end`),
      te_working_translation: false, description_en: `${SAMPLE_NOTE}: a sample listing, not a real product.`, description_te: 'ప్రదర్శన కోసం నమూనా జాబితా; నిజమైన ఉత్పత్తి కాదు.',
      unit_en: p.unit, unit_te: null, price_inr: p.price, min_order_en: p.price ? 'Sample minimum order (demo)' : null, min_order_te: null,
      availability_en: 'Sample availability (demo)', availability_te: null, producer_type: p.type,
      producer_institution_id: p.link === null ? null : id(shg[p.link]!.id), producer_consent_recorded_at: null,
      note_en: `${SAMPLE_NOTE} (demo pack).`, note_te: null, image_media_id: null, sort_order: 9000 + p.n, status: 'draft',
    }, `v_cats[${p.n}] is not null and not exists (select 1 from content.products y where y.district_id = v_d and y.slug = ${sqlString(slug)} and y.deleted_at is null)`));
  }
  b.sql(`  update content.products set status = 'published', producer_consent_recorded_at = coalesce(producer_consent_recorded_at, now())
   where v_public and id in ('${ids[0]}'::uuid, '${ids[1]}'::uuid) and status = 'draft' and source_system = 'demo';`);
}

// ---------------------------------------------------------------------------------------------
// Default mode on a database loaded with the earlier pack: no person on demo records any more (#186, #418)
// ---------------------------------------------------------------------------------------------
export function reconcileUnassigned(b: Block): void {
  b.comment('Default mode (owner decision 28-Nov-2026): a database loaded with the earlier pack has person assignments on the demo');
  b.comment('projects (#186). Remove those demo-tagged assignments, and make any task the daily job made from a demo milestone');
  b.comment('inactive, so the job reminds and escalates nobody about demo data. Only demo-tagged assignments are deleted (nothing');
  b.comment('refers to proj.assignments); no real row is changed. A no-op when nothing is there (the second run writes nothing).');
  b.sql(`  if not v_assign then
    delete from proj.assignments a
     where a.district_id = v_d and a.source_system = 'demo' and a.source_record_id like 'demo:%'
       and exists (select 1 from proj.projects p where p.id = a.project_id and p.source_system = 'demo');
    get diagnostics v_rec_as = row_count;
    update work.tasks t set record_status = 'inactive'
     where t.district_id = v_d and t.source_system = 'platform' and t.source_type = 'milestone' and t.record_status = 'active'
       and exists (select 1 from proj.milestones m where m.id = t.source_id and m.source_system = 'demo');
    get diagnostics v_rec_tasks = row_count;
    if v_rec_as + v_rec_tasks > 0 then
      raise notice 'demo: district %: removed % person assignment(s) on demo projects; % task(s) the daily job made from demo milestones set inactive', v_dcode, v_rec_as, v_rec_tasks;
    end if;
  end if;`);
}
