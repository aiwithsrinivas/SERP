import { createHash } from 'node:crypto';
import { sqlString } from '@serp/seed-gen';
import { demoId, insertIfMissing, intBetween, jsonb, pad, prng, raw, textArray, type Val } from './sql.ts';

/**
 * Builds supabase/demo/load.sql: one PL/pgSQL block per district (looked up by LGD code at run time) that writes the
 * demo pack as the database owner. Geography is read from geo.geo_units at run time (the first four mandals by LGD
 * code and the first six villages of each), so no district or mandal name appears here. Dates are relative to the
 * day of loading (IST). Every row: source_system = 'demo', source_record_id = 'demo:<lgd>:<key>', a stable id
 * md5('serp-demo:<lgd>:<key>'), names that say "Demo" / "(sample)". No person names, phone numbers, Aadhaar or bank
 * account numbers.
 */

export interface DistrictCounts {
  [module: string]: number;
}

export interface LoadResult {
  sql: string;
  counts: DistrictCounts;
}

const SAMPLE_NOTE = 'Sample data for demonstration';
const SAMPLE_NOTE_TE = 'ప్రదర్శన కోసం నమూనా డేటా';
const MANDALS = 4;
const VILLAGES = 6;
const VOS_PER_MANDAL = 3;
const SHGS_PER_VO = 4;

/** Per-district statement builder. */
class Block {
  readonly lines: string[] = [];
  readonly counts: DistrictCounts = {};
  readonly lgd: string;
  constructor(lgd: string) {
    this.lgd = lgd;
  }

  key(k: string): string {
    return `${this.lgd}:${k}`;
  }
  id(k: string): string {
    return demoId(this.key(k));
  }
  src(k: string): string {
    return `demo:${this.key(k)}`;
  }
  comment(text: string): void {
    this.lines.push('', `  -- ${text}`);
  }
  sql(text: string): void {
    this.lines.push(text);
  }
  /** Insert one demo row of `table` keyed `k` unless it exists; counts it under `module`. */
  row(module: string, table: string, k: string, cols: Record<string, Val>, extraGuard?: string): string {
    const id = this.id(k);
    this.lines.push(insertIfMissing(table, id, { ...cols, source_system: 'demo', source_record_id: this.src(k) }, extraGuard));
    this.counts[module] = (this.counts[module] ?? 0) + 1;
    return id;
  }
}

const M = (i: number) => raw(`v_m[${i}]`);
const V = (mandal: number, j: number) => raw(`v_v[${(mandal - 1) * VILLAGES + j}]`);
const D = raw('v_d');
const ROOT = raw('v_root');
const ago = (days: number) => raw(`(v_today - ${days})`);
/** A moment on a past IST day, as timestamptz. */
const at = (days: number, hour = 11) => raw(`(((v_today - ${days})::timestamp + interval '${hour} hours') at time zone 'Asia/Kolkata')`);
const id = (uuid: string) => raw(`'${uuid}'::uuid`);

// ---------------------------------------------------------------------------------------------
// Institutions: ZS -> MS per mandal -> VOs -> SHGs (member counts only), FPOs (promoted by an MS) -> FPGs
// ---------------------------------------------------------------------------------------------
interface Inst {
  key: string;
  type: string;
  id: string;
}

function institutions(b: Block, rand: () => number): { zs: Inst; ms: Inst[]; vo: Inst[][]; shg: Inst[]; fpo: Inst[]; shgVillage: Map<string, Val> } {
  const L = b.lgd;
  b.comment('Institution Registry: a federation (ZS, one MS per mandal, VOs, SHGs with member COUNTS only), FPOs and FPGs.');
  const inst = (key: string, type: string, cols: Record<string, Val>): Inst => ({ key, type, id: b.row('institutions', 'inst.institutions', key, { district_id: D, type_code: type, ...cols }) });
  const link = (key: string, parent: Inst, child: Inst, kind: string, from: number) =>
    b.row('institution_links', 'inst.institution_links', key, { district_id: D, parent_id: id(parent.id), child_id: id(child.id), link_kind: kind, valid_from: ago(from), note: SAMPLE_NOTE });
  const reg = (key: string, of: Inst, type: string, authority: string, n: string, days: number, compliance: string) =>
    b.row('registrations', 'inst.registrations', key, { district_id: D, institution_id: id(of.id), registration_type: type, authority, number: n, registered_on: ago(days), compliance_status: compliance, note: SAMPLE_NOTE });

  const zs = inst('inst:zs:01', 'zs', { geo_unit_id: ROOT, official_code: `DEMO-${L}-ZS-01`, name_en: 'Demo Zilla Samakhya (sample)', name_te: 'డెమో జిల్లా సమాఖ్య (నమూనా)', formed_on: ago(5200), status: 'active' });
  reg('inst:zs:01:reg:societies', zs, 'societies', 'Sample registering authority (demo)', `DEMO-REG-${L}-ZS-01`, 5100, 'compliant');

  const ms: Inst[] = [];
  const vo: Inst[][] = [];
  const shg: Inst[] = [];
  const shgVillage = new Map<string, Val>();
  let shgNo = 0;
  for (let m = 1; m <= MANDALS; m++) {
    const k = `inst:ms:${pad(m, 2)}`;
    const x = inst(k, 'ms', { geo_unit_id: M(m), official_code: `DEMO-${L}-MS-${pad(m, 2)}`, name_en: `Demo Mandal Samakhya ${pad(m, 2)} (sample)`, name_te: `డెమో మండల సమాఖ్య ${pad(m, 2)} (నమూనా)`, formed_on: ago(4800 - m * 30), status: 'active' });
    ms.push(x);
    link(`${k}:link`, zs, x, 'member_of', 4700);
    reg(`${k}:reg:macs`, x, 'macs', 'Sample registering authority (demo)', `DEMO-REG-${L}-MS-${pad(m, 2)}`, 4600, m === 3 ? 'due' : 'compliant');
    const vos: Inst[] = [];
    for (let j = 1; j <= VOS_PER_MANDAL; j++) {
      const n = (m - 1) * VOS_PER_MANDAL + j;
      const vk = `inst:vo:${pad(n, 2)}`;
      const village = V(m, j * 2 - 1);
      const v = inst(vk, 'vo', { geo_unit_id: village, official_code: `DEMO-${L}-VO-${pad(n, 2)}`, name_en: `Demo VO ${pad(n, 2)} (sample)`, name_te: `డెమో గ్రామ సమాఖ్య ${pad(n, 2)} (నమూనా)`, formed_on: ago(3900 - n * 20), status: 'active' });
      vos.push(v);
      link(`${vk}:link`, x, v, 'member_of', 3800);
      if (n % 2 === 1) reg(`${vk}:reg:societies`, v, 'societies', 'Sample registering authority (demo)', `DEMO-REG-${L}-VO-${pad(n, 2)}`, 3700, n % 3 === 0 ? 'overdue' : 'compliant');
      for (let s = 1; s <= SHGS_PER_VO; s++) {
        shgNo++;
        const sk = `inst:shg:${pad(shgNo, 3)}`;
        const formed = intBetween(rand, 400, 3400);
        const h = inst(sk, 'shg', {
          geo_unit_id: village, official_code: shgNo % 7 === 0 ? null : `DEMO-${L}-SHG-${pad(shgNo, 3)}`,
          name_en: `Demo SHG ${pad(shgNo, 3)} (sample)`, name_te: shgNo % 4 === 0 ? null : `డెమో స్వయం సహాయక సంఘం ${pad(shgNo, 3)} (నమూనా)`,
          formed_on: shgNo % 5 === 0 ? null : ago(formed), status: shgNo === 7 || shgNo === 23 ? 'dormant' : 'active',
        });
        shg.push(h);
        shgVillage.set(h.id, village);
        link(`${sk}:link`, v, h, 'member_of', Math.min(formed, 1500));
        if (shgNo % 6 !== 0) {
          b.row('shg_details', 'inst.shg_details', `${sk}:details`, {
            district_id: D, institution_id: id(h.id), members_count: intBetween(rand, 10, 15), members_as_of: ago(intBetween(rand, 15, 60)),
            grade: ['A', 'B', 'C'][intBetween(rand, 0, 2)]!, meeting_frequency: ['weekly', 'fortnightly', 'monthly'][intBetween(rand, 0, 2)]!,
            bank_linked: rand() < 0.75,
          });
        }
      }
    }
    vo.push(vos);
  }

  const fpo: Inst[] = [];
  for (let f = 1; f <= 2; f++) {
    const k = `inst:fpo:${pad(f, 2)}`;
    const x = inst(k, 'fpo', { geo_unit_id: M(f), official_code: `DEMO-${L}-FPO-${pad(f, 2)}`, name_en: `Demo FPO ${pad(f, 2)} — sample`, name_te: `డెమో రైతు ఉత్పత్తిదారుల సంస్థ ${pad(f, 2)} (నమూనా)`, formed_on: ago(1800 - f * 200), status: 'active' });
    fpo.push(x);
    link(`${k}:link`, ms[f - 1]!, x, 'promoted_by', 1700 - f * 200);
    reg(`${k}:reg:company`, x, 'companies_act_pc', 'Sample registering authority (demo)', `DEMO-REG-${L}-FPO-${pad(f, 2)}`, 1650 - f * 200, 'compliant');
    reg(`${k}:reg:gst`, x, 'gst', 'Sample tax authority (demo)', `DEMO-GST-${L}-FPO-${pad(f, 2)}`, 1500 - f * 200, f === 2 ? 'due' : 'compliant');
    const holders = intBetween(rand, 300, 900);
    b.row('fpo_details', 'inst.fpo_details', `${k}:details`, {
      district_id: D, institution_id: id(x.id), legal_form: 'producer_company', shareholders_count: holders,
      women_shareholders_count: Math.floor(holders * (0.55 + rand() * 0.4)), shareholders_as_of: ago(30), share_capital_inr: holders * 1000,
      commodities: textArray(f === 1 ? ['Sample millets (demo)', 'Sample pulses (demo)'] : ['Sample turmeric (demo)', 'Sample vegetables (demo)']),
      ceo_in_place: f === 1, turnover_inr: intBetween(rand, 15, 90) * 100000, turnover_fy: raw('proj.financial_year_of(v_today - 365)'),
    });
    for (let g = 1; g <= 2; g++) {
      const gk = `inst:fpg:${pad((f - 1) * 2 + g, 2)}`;
      const y = inst(gk, 'fpg', { geo_unit_id: V(f, g + 1), official_code: null, name_en: `Demo FPG ${pad((f - 1) * 2 + g, 2)} (sample)`, name_te: `డెమో రైతు ఉత్పత్తిదారుల బృందం ${pad((f - 1) * 2 + g, 2)} (నమూనా)`, formed_on: ago(1200 - g * 90), status: 'active' });
      link(`${gk}:link`, x, y, 'member_of', 1100 - g * 90);
    }
  }

  // Verification (reported -> verified) after the children exist: a details change sends a verified record back to
  // reported, so details and registrations are verified first, then the institutions. As the owner without a session
  // the trust guard allows it; verified_by stays null (a system step) and verified_at is now().
  const verified = [zs, ms[0]!, ms[1]!, fpo[0]!, ...vo.flat().filter((_, i) => i % 2 === 0), ...shg.filter((_, i) => (i + 1) % 3 === 0)];
  const ids = verified.map((x) => `'${x.id}'::uuid`).join(', ');
  b.comment('Verify a share of the records (no data change in the same step, as the trust guard requires).');
  b.sql(`  update inst.registrations set trust_level = 'verified' where institution_id in (${ids}) and source_system = 'demo' and trust_level = 'reported';`);
  b.sql(`  update inst.shg_details set trust_level = 'verified' where institution_id in (${ids}) and source_system = 'demo' and trust_level = 'reported';`);
  b.sql(`  update inst.fpo_details set trust_level = 'verified' where institution_id in (${ids}) and source_system = 'demo' and trust_level = 'reported';`);
  b.sql(`  update inst.institutions set trust_level = 'verified' where id in (${ids}) and source_system = 'demo' and trust_level = 'reported';`);
  return { zs, ms, vo, shg, fpo, shgVillage };
}

// ---------------------------------------------------------------------------------------------
// Custom Hiring Centres
// ---------------------------------------------------------------------------------------------
interface Centre {
  id: string;
  equipment: { id: string; type: string; working: boolean }[];
}

const RATE: Record<string, { unit: string; rate: number; market: number }> = {
  tractor: { unit: 'hour', rate: 800, market: 1000 },
  rotavator: { unit: 'acre', rate: 1100, market: 1400 },
  power_tiller: { unit: 'hour', rate: 450, market: 600 },
  sprayer: { unit: 'day', rate: 250, market: 350 },
  thresher: { unit: 'hour', rate: 650, market: 800 },
  cultivator: { unit: 'acre', rate: 700, market: 900 },
  seed_drill: { unit: 'acre', rate: 600, market: 750 },
  trailer: { unit: 'trip', rate: 400, market: 500 },
};

function centres(b: Block, rand: () => number, inst: ReturnType<typeof institutions>): Centre[] {
  b.comment('Custom Hiring Centres: equipment, rate cards, a month of hire log entries (hirer "Sample hirer" or blank), maintenance.');
  const plans = [
    { n: 1, mandal: 1, kind: 'fpo', by: inst.fpo[0]!, types: ['tractor', 'rotavator', 'power_tiller', 'sprayer', 'thresher'], broken: 'thresher', reason: 'repair_pending', opened: 720 },
    { n: 2, mandal: 3, kind: 'vo', by: inst.vo[2]![0]!, types: ['tractor', 'cultivator', 'seed_drill', 'sprayer', 'trailer'], broken: 'seed_drill', reason: 'no_driver', opened: 410 },
  ];
  const out: Centre[] = [];
  for (const p of plans) {
    const k = `chc:${pad(p.n, 2)}`;
    const centre = b.row('chc', 'chc.centres', k, {
      district_id: D, geo_unit_id: M(p.mandal), name_en: `Demo Custom Hiring Centre ${pad(p.n, 2)} (sample)`, name_te: `డెమో కస్టమ్ హైరింగ్ సెంటర్ ${pad(p.n, 2)} (నమూనా)`,
      managed_by_kind: p.kind, managed_by_institution_id: id(p.by.id), opened_on: ago(p.opened), committee_formed_on: ago(p.opened + 30),
      committee_size: 7, committee_note: `${SAMPLE_NOTE} (counts only)`, status: 'operational', notes: SAMPLE_NOTE,
      trust_level: 'verified', verified_at: raw('now()'),
    });
    const equipment: Centre['equipment'] = [];
    p.types.forEach((type, i) => {
      const working = type !== p.broken;
      const eq = b.row('chc', 'chc.equipment', `${k}:eq:${pad(i + 1, 2)}`, {
        centre_id: id(centre), district_id: D, equipment_type: type, label: `Demo ${type.replace('_', ' ')} ${pad(i + 1, 2)} (sample)`,
        make: 'Sample make (demo)', model: 'Sample model (demo)', specification: SAMPLE_NOTE, registration_no: type === 'tractor' ? `DEMO-${pad(p.n, 2)}` : null,
        purchase_value: intBetween(rand, 4, 60) * 10000, purchased_on: ago(p.opened - 10), condition: working ? (i % 2 === 0 ? 'good' : 'new') : 'poor',
        is_working: working, not_working_reason: working ? null : p.reason, not_working_note: working ? null : SAMPLE_NOTE,
        trust_level: working ? 'verified' : 'reported', verified_at: working ? raw('now()') : null,
      });
      equipment.push({ id: eq, type, working });
      const r = RATE[type]!;
      b.row('chc', 'chc.rate_cards', `${k}:rate:${type}`, {
        centre_id: id(centre), district_id: D, equipment_type: type, charge_unit: r.unit, rate: r.rate, market_rate: r.market,
        effective_from: ago(365), approved_note: `Sample committee rate (demo)`, trust_level: 'verified', verified_at: raw('now()'),
      });
    });
    const working = equipment.filter((e) => e.working);
    for (let h = 1; h <= 14; h++) {
      const e = working[(h - 1) % working.length]!;
      const r = RATE[e.type]!;
      const qty = intBetween(rand, 1, 8);
      const charges = qty * r.rate;
      const cancelled = h === 9;
      const day = 2 * h - 1;
      b.row('chc', 'chc.bookings', `${k}:hire:${pad(h, 2)}`, {
        centre_id: id(centre), equipment_id: id(e.id), district_id: D, hire_date: ago(day), quantity: qty, charge_unit: r.unit, rate: r.rate,
        charges: cancelled ? 0 : charges, amount_received: cancelled ? 0 : h % 4 === 0 ? Math.round(charges / 2) : charges,
        requester_name: h % 2 === 0 ? 'Sample hirer' : null, requester_village_id: V(p.mandal, 1 + (h % VILLAGES)),
        status: cancelled ? 'cancelled' : 'completed', notes: SAMPLE_NOTE,
        trust_level: day > 14 ? 'verified' : 'reported', verified_at: day > 14 ? raw('now()') : null,
      });
    }
    const brokenEq = equipment.find((e) => !e.working)!;
    b.row('chc', 'chc.maintenance', `${k}:mnt:01`, {
      centre_id: id(centre), equipment_id: id(working[0]!.id), district_id: D, kind: 'service', started_on: ago(45), completed_on: ago(44),
      downtime_days: 1, cost: 3500, description: `Routine service (sample). ${SAMPLE_NOTE}`, done_by: 'Sample workshop (demo)',
    });
    b.row('chc', 'chc.maintenance', `${k}:mnt:02`, {
      centre_id: id(centre), equipment_id: id(brokenEq.id), district_id: D, kind: 'repair', started_on: ago(12), completed_on: null,
      downtime_days: null, cost: null, description: `Repair awaited (sample). ${SAMPLE_NOTE}`, done_by: 'Sample workshop (demo)',
    });
    out.push({ id: centre, equipment });
  }
  return out;
}

// ---------------------------------------------------------------------------------------------
// Integrated Farming Clusters and LSCs
// ---------------------------------------------------------------------------------------------
const ACTIVITIES = [
  { en: 'Demo kitchen gardens (sample)', te: 'డెమో కిచెన్ గార్డెన్లు (నమూనా)', category: 'agri', unit: 'households', target: 40 },
  { en: 'Demo backyard poultry units (sample)', te: 'డెమో పెరటి కోళ్ల యూనిట్లు (నమూనా)', category: 'livestock', unit: 'number', target: 25 },
  { en: 'Demo vermicompost pits (sample)', te: 'డెమో వర్మీకంపోస్ట్ గుంతలు (నమూనా)', category: 'production', unit: 'number', target: 15 },
  { en: 'Demo produce aggregation (sample)', te: 'డెమో ఉత్పత్తుల సేకరణ (నమూనా)', category: 'marketing', unit: 'tonnes', target: 8 },
];

function clusters(b: Block, rand: () => number, inst: ReturnType<typeof institutions>): string[] {
  const L = b.lgd;
  b.comment('Integrated Farming Clusters: areas, the plan of the current quarter, achievements, an LSC with services (linked to demo FPOs).');
  const plans = [
    { n: 1, mandal: 1, phase: 'I', fpo: inst.fpo[1]!, target: 600, covered: 410, areas: [M(2), V(1, 4), V(1, 5), V(1, 6)], lsc: 'operational' },
    { n: 2, mandal: 4, phase: 'II', fpo: inst.fpo[0]!, target: 450, covered: 120, areas: [V(4, 1), V(4, 2)], lsc: 'premises_identified' },
  ];
  const out: string[] = [];
  for (const p of plans) {
    const k = `ifc:${pad(p.n, 2)}`;
    const cluster = b.row('ifc', 'ifc.clusters', k, {
      district_id: D, geo_unit_id: M(p.mandal), cluster_code: `DEMO-${L}-IFC-${pad(p.n, 2)}`, name_en: `Demo Integrated Farming Cluster ${pad(p.n, 2)} (sample)`,
      name_te: `డెమో సమీకృత వ్యవసాయ క్లస్టర్ ${pad(p.n, 2)} (నమూనా)`, phase: p.phase, linked_fpo_institution_id: id(p.fpo.id),
      target_households: p.target, covered_households: p.covered, covered_as_of: ago(10), covered_source: SAMPLE_NOTE, notes: SAMPLE_NOTE,
      trust_level: 'verified', verified_at: raw('now()'),
    });
    out.push(cluster);
    p.areas.forEach((area, i) => {
      b.row('ifc', 'ifc.cluster_areas', `${k}:area:${pad(i + 1, 2)}`, { cluster_id: id(cluster), district_id: D, area_unit_id: area },
        `not exists (select 1 from ifc.cluster_areas y where y.cluster_id = '${b.id(k)}'::uuid and y.area_unit_id = ${area.sql} and y.deleted_at is null) and ${area.sql} <> v_m[${p.mandal}]`);
    });
    ACTIVITIES.forEach((a, i) => {
      for (let month = 0; month < 3; month++) {
        const lk = `${k}:plan:${pad(i + 1, 2)}:${month}`;
        const line = b.row('ifc', 'ifc.plan_lines', lk, {
          cluster_id: id(cluster), district_id: D, activity_en: a.en, activity_te: a.te, category: a.category, funding_source: 'Sample fund line (demo)',
          period_month: raw(`(v_qstart + interval '${month} months')::date`), target_value: a.target, target_unit: a.unit,
          trust_level: month === 0 ? 'verified' : 'reported', verified_at: month === 0 ? raw('now()') : null,
        });
        const pct = 0.45 + rand() * 0.5;
        const value = Math.max(1, Math.round(a.target * pct * (p.n === 1 ? 1 : 0.6)));
        b.row('ifc', 'ifc.achievements', `${lk}:ach`, {
          plan_line_id: id(line), cluster_id: id(cluster), district_id: D,
          achieved_on: raw(`least((v_qstart + interval '${month} months')::date + 12, v_today)`), value,
          source_note: SAMPLE_NOTE, notes: 'Demo achievement (sample)', trust_level: month === 0 ? 'verified' : 'reported', verified_at: month === 0 ? raw('now()') : null,
        }, `(v_qstart + interval '${month} months')::date <= v_today`);
      }
    });
    const lsc = b.row('ifc', 'ifc.lscs', `${k}:lsc`, {
      cluster_id: id(cluster), district_id: D, name_en: `Demo Livelihood Service Centre ${pad(p.n, 2)} (sample)`, name_te: `డెమో జీవనోపాధి సేవా కేంద్రం ${pad(p.n, 2)} (నమూనా)`,
      status: p.lsc, services: textArray(p.lsc === 'operational' ? ['inputs', 'advisory', 'chc_booking', 'market_linkage'] : ['inputs']),
      location_unit_id: p.areas[1] ?? M(p.mandal), location_note: 'Sample premises (demo)', opened_on: p.lsc === 'operational' ? ago(200) : null,
    });
    if (p.lsc === 'operational') {
      const services = ['inputs', 'advisory', 'chc_booking', 'market_linkage'];
      for (let s = 1; s <= 8; s++) {
        b.row('ifc', 'ifc.lsc_services', `${k}:lsc:svc:${pad(s, 2)}`, {
          lsc_id: id(lsc), cluster_id: id(cluster), district_id: D, service: services[(s - 1) % services.length]!, served_on: ago(s * 7),
          households_served: intBetween(rand, 5, 40), value_inr: intBetween(rand, 2, 30) * 1000, description: SAMPLE_NOTE,
        });
      }
    }
  }
  return out;
}

// ---------------------------------------------------------------------------------------------
// Projects: both seeded templates; accepted and pending events; a late milestone with a delay reason
// ---------------------------------------------------------------------------------------------
interface Ev {
  kind: 'status_change' | 'progress_update' | 'issue';
  day: number;
  to?: string;
  reason?: string;
  note?: string;
  pending?: boolean;
  qty?: Record<string, number>;
}

function events(b: Block, base: string, project: string, unit: string | null, list: Ev[]): void {
  list.forEach((e, i) => {
    b.row('projects', 'proj.events', `${base}:ev:${pad(i + 1, 2)}`, {
      project_id: id(project), unit_id: unit ? id(unit) : null, district_id: D, kind: e.kind, to_stage: e.to ?? null,
      reason_code: e.reason ?? null, note: e.note ?? `${SAMPLE_NOTE}.`, quantities: jsonb(e.qty ?? {}), occurred_at: at(e.day),
      actor_type: 'system', source: 'portal', review_state: e.pending ? 'pending' : 'auto_accepted',
    });
  });
}

function projects(b: Block, rand: () => number, inst: ReturnType<typeof institutions>, chcs: Centre[], ifcs: string[]): void {
  b.comment('Projects (generic facility template): accepted stage moves, a late milestone with its delay reason, pending updates for review.');
  const fac = raw('v_type_fac');
  const ent = raw('v_type_ent');
  const facility = [
    {
      n: 1, place: M(1), start: 150, name: 'Demo processing unit project (sample)', amount: 2500000, prog: raw('v_prog[1]'),
      ev: [
        { kind: 'status_change', day: 130, to: 'funds_released' }, { kind: 'status_change', day: 120, to: 'fpo_identified' },
        { kind: 'status_change', day: 110, to: 'due_diligence' },
        { kind: 'status_change', day: 100, to: 'dpr_approved', reason: 'other', note: 'Sample delay for demonstration: the DPR was revised once (demo).' },
        { kind: 'status_change', day: 90, to: 'agreement' }, { kind: 'status_change', day: 75, to: 'works' },
        { kind: 'progress_update', day: 30, note: 'Civil works about half done (sample update).', qty: { percent_complete: 50 } },
        { kind: 'issue', day: 20, note: 'Sample issue: power connection awaited (demo).' },
        { kind: 'status_change', day: 2, to: 'installed', reason: 'water_issue', note: 'Installed after the water connection (sample, awaiting review).', pending: true },
      ] as Ev[],
      units: [
        { kind: 'facility', label: 'Demo processing shed (sample)', place: V(1, 2), ev: [{ kind: 'status_change', day: 70, to: 'works' }, { kind: 'status_change', day: 15, to: 'grounded' }] as Ev[] },
        { kind: 'asset', label: 'Demo grading machine (sample)', place: V(1, 3), ev: [{ kind: 'status_change', day: 60, to: 'works' }] as Ev[] },
      ],
    },
    {
      n: 2, place: M(3), start: 40, name: 'Demo storage godown project (sample)', amount: 1200000, prog: raw('v_prog[2]'),
      ev: [
        { kind: 'status_change', day: 15, to: 'funds_released' },
        { kind: 'status_change', day: 1, to: 'fpo_identified', note: 'Sample update from the field, awaiting review.', pending: true },
      ] as Ev[],
      units: [{ kind: 'site', label: 'Demo godown site (sample)', place: V(3, 2), ev: [] as Ev[] }],
    },
    {
      n: 3, place: ROOT, start: 210, name: 'Demo custom hiring equipment project (sample)', amount: 1800000, prog: raw('v_prog[3]'),
      ev: [
        { kind: 'status_change', day: 185, to: 'funds_released' }, { kind: 'status_change', day: 175, to: 'fpo_identified' },
        { kind: 'status_change', day: 165, to: 'due_diligence' },
        { kind: 'status_change', day: 155, to: 'dpr_approved', reason: 'other', note: 'Sample delay for demonstration: estimates were re-done (demo).' },
        { kind: 'status_change', day: 140, to: 'agreement' }, { kind: 'status_change', day: 130, to: 'works' },
        { kind: 'status_change', day: 105, to: 'installed', reason: 'water_issue' }, { kind: 'status_change', day: 60, to: 'operating' },
      ] as Ev[],
      units: [
        { kind: 'asset', label: 'Demo tractor unit (sample)', place: M(3), ev: [{ kind: 'status_change', day: 125, to: 'works' }, { kind: 'status_change', day: 104, to: 'grounded' }, { kind: 'status_change', day: 58, to: 'operating' }] as Ev[] },
        { kind: 'asset', label: 'Demo harvester unit (sample)', place: M(2), ev: [{ kind: 'status_change', day: 120, to: 'works' }, { kind: 'status_change', day: 100, to: 'grounded' }] as Ev[] },
      ],
    },
  ];
  const projectIds: string[] = [];
  let tractorUnit = '';
  for (const p of facility) {
    const k = `prj:${pad(p.n, 2)}`;
    const project = b.row('projects', 'proj.projects', k, {
      district_id: D, geo_unit_id: p.place, project_type_id: fac, programme_id: p.prog, name_en: p.name, name_te: null,
      description: `${SAMPLE_NOTE}. Not a real project.`, source_reference: 'Sample sanction letter (demo)', sanctioned_on: ago(p.start + 5),
      start_date: ago(p.start), sanctioned_amount: p.amount, details: jsonb({ gramanidhi_proposal_id: `DEMO-REF-${pad(p.n, 2)} (sample)`, capacity_mt_per_day: p.n * 2 }),
    }, 'v_type_fac is not null');
    projectIds.push(project);
    events(b, k, project, null, p.ev);
    p.units.forEach((u, i) => {
      const uk = `${k}:unit:${pad(i + 1, 2)}`;
      const unit = b.row('projects', 'proj.units', uk, {
        project_id: id(project), district_id: D, geo_unit_id: u.place, unit_kind: u.kind, label: u.label, activity_en: `${SAMPLE_NOTE} (unit)`,
        investment_amount: intBetween(rand, 3, 12) * 100000, start_date: ago(p.start - 10),
      }, `exists (select 1 from proj.projects y where y.id = '${project}'::uuid)`);
      if (p.n === 3 && i === 0) tractorUnit = unit;
      events(b, uk, project, unit, u.ev);
    });
  }
  // Links of the facility projects.
  const plink = (key: string, project: string, cols: Record<string, Val>, guard?: string) =>
    b.row('projects', 'proj.links', key, { project_id: id(project), district_id: D, valid_from: ago(100), note: SAMPLE_NOTE, ...cols },
      `exists (select 1 from proj.projects y where y.id = '${project}'::uuid)${guard ? ` and ${guard}` : ''}`);
  plink('prj:01:link:fpo', projectIds[0]!, { object_type: 'institution', institution_id: id(inst.fpo[0]!.id), role: 'implementing_body' });
  plink('prj:01:link:programme', projectIds[0]!, { object_type: 'programme', programme_id: raw('v_prog[1]'), role: 'funded_by' }, 'v_prog[1] is not null');
  plink('prj:01:link:chc', projectIds[0]!, { object_type: 'chc_centre', chc_centre_id: id(chcs[0]!.id), role: 'delivery_point' });
  plink('prj:01:link:ifc', projectIds[0]!, { object_type: 'ifc_cluster', ifc_cluster_id: id(ifcs[0]!), role: 'located_in' });
  plink('prj:01:link:place', projectIds[0]!, { object_type: 'geo_unit', object_geo_unit_id: V(1, 2), role: 'location' });
  plink('prj:02:link:ms', projectIds[1]!, { object_type: 'institution', institution_id: id(inst.ms[2]!.id), role: 'fund_recipient' });
  plink('prj:02:link:place', projectIds[1]!, { object_type: 'geo_unit', object_geo_unit_id: M(3), role: 'coverage' });
  plink('prj:03:link:vo', projectIds[2]!, { object_type: 'institution', institution_id: id(inst.vo[1]![0]!.id), role: 'beneficiary', members_covered: 120 });
  plink('prj:03:link:programme', projectIds[2]!, { object_type: 'programme', programme_id: raw('v_prog[3]'), role: 'counts_towards' }, 'v_prog[3] is not null');
  plink('prj:03:link:ifc', projectIds[2]!, { object_type: 'ifc_cluster', ifc_cluster_id: id(ifcs[1]!), role: 'covers' });
  plink('prj:03:link:chc', projectIds[2]!, { object_type: 'chc_centre', chc_centre_id: id(chcs[1]!.id), role: 'created_by_project' });

  // The tractor of the second centre is the counted unit of project 3 (chc.equipment.unit_id -> proj.units).
  b.sql(`  update chc.equipment set unit_id = '${tractorUnit}'::uuid where id = '${chcs[1]!.equipment[0]!.id}'::uuid and unit_id is null\n     and exists (select 1 from proj.units y where y.id = '${tractorUnit}'::uuid);`);

  b.comment('Women entrepreneurs pipeline: individual enterprises across the stages, each linked to a demo SHG (no names).');
  const project = b.row('projects', 'proj.projects', 'prj:ent', {
    district_id: D, geo_unit_id: ROOT, project_type_id: ent, programme_id: null, name_en: 'Demo women entrepreneurs pipeline (sample)',
    name_te: 'డెమో మహిళా వ్యవస్థాపకుల పైప్‌లైన్ (నమూనా)', description: `${SAMPLE_NOTE}. Enterprises are known by their code only.`,
    source_reference: null, sanctioned_on: null, start_date: ago(240), sanctioned_amount: null, details: jsonb({}),
  }, 'v_type_ent is not null');
  projectIds.push(project);
  const sectors = ['agriculture', 'livestock', 'manufacturing', 'horticulture', 'services', 'fisheries', 'trading', 'sericulture', 'apiculture'];
  for (let u = 1; u <= 16; u++) {
    const uk = `prj:ent:unit:${pad(u, 2)}`;
    const start = 60 + u * 8;
    const shg = inst.shg[(u * 3 - 1) % inst.shg.length]!;
    const sanctioned = u >= 7 && u !== 16;
    const unit = b.row('projects', 'proj.units', uk, {
      project_id: id(project), district_id: D, geo_unit_id: inst.shgVillage.get(shg.id)!, unit_kind: 'individual_enterprise', label: null,
      sector_code: sectors[(u - 1) % sectors.length]!, activity_en: `Sample ${sectors[(u - 1) % sectors.length]!} enterprise (demo)`, is_new_enterprise: u % 3 !== 0,
      investment_amount: intBetween(rand, 5, 30) * 10000, credit_amount: sanctioned ? intBetween(rand, 3, 20) * 10000 : null,
      credit_programme_id: sanctioned ? raw('v_credit[1]') : null, start_date: ago(start),
    }, `exists (select 1 from proj.projects y where y.id = '${project}'::uuid)`);
    let ev: Ev[] = [];
    if (u === 5 || u === 6) ev = [{ kind: 'status_change', day: 3, to: 'credit_sanctioned', note: 'Loan sanctioned (sample update, awaiting review).', pending: true }];
    else if (u === 7 || u === 8) ev = [{ kind: 'status_change', day: start - 20, to: 'credit_sanctioned' }];
    else if (u === 9) ev = [{ kind: 'status_change', day: start - 20, to: 'credit_sanctioned' }, { kind: 'status_change', day: start - 40, to: 'dropped', reason: 'fund_lapse' }];
    else if (u === 10 || u === 11) ev = [{ kind: 'status_change', day: start - 20, to: 'credit_sanctioned' }, { kind: 'status_change', day: 2, to: 'grounded', note: 'Asset grounded (sample update, awaiting review).', pending: true }];
    else if (u >= 12 && u <= 15) ev = [{ kind: 'status_change', day: start - 20, to: 'credit_sanctioned' }, { kind: 'status_change', day: start - 45, to: 'grounded' }];
    else if (u === 16) ev = [{ kind: 'status_change', day: start - 30, to: 'on_hold', reason: 'beneficiary_not_interested' }];
    events(b, uk, project, unit, ev);
    b.row('projects', 'proj.links', `${uk}:shg`, {
      project_id: id(project), unit_id: id(unit), district_id: D, object_type: 'institution', institution_id: id(shg.id), role: 'enterprise_shg',
      valid_from: ago(start), note: SAMPLE_NOTE,
    }, `exists (select 1 from proj.units y where y.id = '${unit}'::uuid)`);
  }

  b.comment('Assignments: only to people who already hold a current role in the district (looked up; skipped when none).');
  projectIds.forEach((p, i) => {
    const k = i < 3 ? `prj:${pad(i + 1, 2)}` : 'prj:ent';
    b.row('projects', 'proj.assignments', `${k}:as:owner`, { project_id: id(p), district_id: D, assignee_user_id: raw('v_owner'), role: 'owner', valid_from: ago(30), note: SAMPLE_NOTE },
      `v_owner is not null and exists (select 1 from proj.projects y where y.id = '${p}'::uuid)`);
    b.row('projects', 'proj.assignments', `${k}:as:reviewer`, { project_id: id(p), district_id: D, assignee_user_id: raw('v_reviewer'), role: 'reviewer', valid_from: ago(30), note: SAMPLE_NOTE },
      `v_reviewer is not null and exists (select 1 from proj.projects y where y.id = '${p}'::uuid)`);
  });

  b.comment('Legs and milestones are written by the spine from the template; tag them as demo rows of their demo project.');
  const list = projectIds.map((p) => `'${p}'::uuid`).join(', ');
  b.sql(`  update proj.legs l set source_system = 'demo', source_record_id = 'demo:${b.lgd}:leg:' || l.project_id::text || ':' || l.key\n   where l.project_id in (${list}) and l.source_system is distinct from 'demo';`);
  b.sql(`  update proj.milestones m set source_system = 'demo', source_record_id = 'demo:${b.lgd}:milestone:' || m.project_id::text || ':' || coalesce(m.unit_id::text, 'project') || ':' || m.code\n   where m.project_id in (${list}) and m.source_system is distinct from 'demo';`);
}

// ---------------------------------------------------------------------------------------------
// Market: buyers, lots (draft / checked; published only with the with-public switch), enquiries with matches
// ---------------------------------------------------------------------------------------------
function market(b: Block, inst: ReturnType<typeof institutions>): void {
  b.comment('Produce and buyers: buyers, lots in draft and checked states (none published unless serp.demo_with_public = on), enquiries with matches.');
  const buyers = [
    { n: 1, type: 'trader', name: 'Demo buyer 01 — sample traders' },
    { n: 2, type: 'processor', name: 'Demo buyer 02 — sample processors' },
    { n: 3, type: 'retailer', name: 'Demo buyer 03 — sample retail chain' },
  ].map((x) => ({ ...x, id: b.row('market', 'mkt.buyers', `mkt:buyer:${pad(x.n, 2)}`, {
    district_id: D, name: x.name, buyer_type: x.type, place: 'Sample place (demo)', contact_email: `demo.buyer${pad(x.n, 2)}@example.com`,
    website: null, notes: SAMPLE_NOTE,
  }, `not exists (select 1 from mkt.buyers y where y.district_id = v_d and lower(btrim(y.name)) = lower(${sqlString(x.name)}) and y.deleted_at is null)`) }));

  const qty = (c: number, stage: 'expected' | 'stock', low: number, high: number) => ({
    kind: raw(`v_ck[${c}]`), commodity_id: raw(`v_c[${c}]`),
    stage: raw(`case when v_ck[${c}] = 'service' then null else '${stage}' end`),
    qty_low_t: raw(`case when v_ck[${c}] <> 'service' and '${stage}' = 'expected' then ${low} end`),
    qty_high_t: raw(`case when v_ck[${c}] <> 'service' and '${stage}' = 'expected' then ${high} end`),
    qty_t: raw(`case when v_ck[${c}] <> 'service' and '${stage}' = 'stock' then ${high} end`),
    capacity_text: raw(`case when v_ck[${c}] = 'service' then 'Sample capacity (demo)' end`),
  });
  const lots = [
    { n: 1, c: 1, stage: 'expected' as const, low: 40, high: 60, months: [1, 2, 3], checked: false, variety: 'Demo variety A (sample)', producers: [inst.fpo[0]!, inst.shg[2]!] },
    { n: 2, c: 2, stage: 'stock' as const, low: 0, high: 12, months: [11, 12, 1, 2], checked: true, variety: 'Demo variety B (sample)', producers: [inst.fpo[1]!] },
    { n: 3, c: 3, stage: 'expected' as const, low: 5, high: 8, months: [3, 4, 5], checked: false, variety: 'Demo variety C (sample)', producers: [inst.shg[5]!, inst.shg[8]!] },
    { n: 4, c: 1, stage: 'stock' as const, low: 0, high: 20, months: [11, 12], checked: true, variety: 'Demo variety D (sample)', producers: [inst.fpo[0]!] },
  ];
  const lotIds: string[] = [];
  for (const l of lots) {
    const k = `mkt:lot:${pad(l.n, 2)}`;
    const lot = b.row('market', 'mkt.lots', k, {
      district_id: D, geo_unit_id: M(l.n === 3 ? 2 : 1), ...qty(l.c, l.stage, l.low, l.high), variety: l.variety,
      months: raw(`'{${l.months.join(',')}}'::smallint[]`), season_year: raw('extract(year from v_today)::smallint'), grade: 'Sample grade (demo)',
      certifications: textArray([]), packing: 'Sample packing (demo)', notes: SAMPLE_NOTE, status: 'draft',
      verified_at: l.checked ? raw('now()') : null, check_note: l.checked ? 'Sample check (demo)' : null, trust_level: l.checked ? 'verified' : 'reported',
    }, `v_c[${l.c}] is not null`);
    lotIds.push(lot);
    l.producers.forEach((x, i) => {
      b.row('market', 'mkt.lot_producers', `${k}:producer:${pad(i + 1, 2)}`, { lot_id: id(lot), institution_id: id(x.id), district_id: D, share_t: null, note: SAMPLE_NOTE },
        `exists (select 1 from mkt.lots y where y.id = '${lot}'::uuid)`);
    });
  }
  // Optional public sample lot (one per district), only when the loader is asked for it.
  const pub = b.row('market', 'mkt.lots', 'mkt:lot:public', {
    district_id: D, geo_unit_id: M(1), ...qty(2, 'stock', 0, 10), variety: 'Sample lot (demo)', months: raw(`'{1,2,3,4,5,6,7,8,9,10,11,12}'::smallint[]`),
    season_year: raw('extract(year from v_today)::smallint'), grade: 'Sample grade (demo)', certifications: textArray([]), packing: 'Sample packing (demo)',
    notes: `${SAMPLE_NOTE}. Published only because the demo pack was loaded with --with-public.`, status: 'published', verified_at: raw('now()'),
    check_note: 'Sample check (demo)', published_at: raw('now()'), trust_level: 'published',
  }, 'v_public and v_c[2] is not null');
  b.row('market', 'mkt.lot_producers', 'mkt:lot:public:producer:01', { lot_id: id(pub), institution_id: id(inst.fpo[1]!.id), district_id: D, share_t: null, note: SAMPLE_NOTE },
    `exists (select 1 from mkt.lots y where y.id = '${pub}'::uuid)`);
  b.counts['market'] = (b.counts['market'] ?? 0) - 2; // the public lot and its producer are optional: not counted by default

  const enquiries = [
    { n: 1, lot: 0, buyer: 0, stage: 'enquiry', channel: 'email', days: 5, qty: 20, matches: [] as { inst: Inst; qty: number }[] },
    { n: 2, lot: 1, buyer: 1, stage: 'matched', channel: 'phone', days: 12, qty: 12, matches: [{ inst: inst.fpo[1]!, qty: 8 }, { inst: inst.shg[11]!, qty: 4 }] },
    { n: 3, lot: 3, buyer: 2, stage: 'introduced', channel: 'letter', days: 20, qty: 15, matches: [{ inst: inst.fpo[0]!, qty: 15 }] },
  ];
  for (const e of enquiries) {
    const k = `mkt:enq:${pad(e.n, 2)}`;
    const buyer = buyers[e.buyer]!;
    const lot = lotIds[e.lot]!;
    const enq = b.row('market', 'mkt.enquiries', k, {
      district_id: D, lot_id: id(lot), commodity_id: raw(`(select y.commodity_id from mkt.lots y where y.id = '${lot}'::uuid)`), buyer_id: id(buyer.id),
      organisation: buyer.name, buyer_type: buyer.type, contact_name: 'Sample contact (demo)', contact_email: `demo.buyer${pad(buyer.n, 2)}@example.com`,
      channel: e.channel, received_on: ago(e.days), quantity_t: e.qty, delivery_place: 'Sample delivery place (demo)', preferred_from: ago(-15),
      preferred_to: ago(-60), quality_requirements: 'Sample quality requirement (demo)', consent_at: at(e.days),
      buyer_checked_at: e.stage === 'enquiry' ? null : at(e.days - 1), buyer_check_note: e.stage === 'enquiry' ? null : 'Sample call-back check (demo)',
      stage: e.stage, introduced_at: e.stage === 'introduced' ? at(e.days - 3) : null, notes: SAMPLE_NOTE,
    }, `exists (select 1 from mkt.lots y where y.id = '${lot}'::uuid)`);
    e.matches.forEach((m, i) => {
      b.row('market', 'mkt.lot_matches', `${k}:match:${pad(i + 1, 2)}`, { enquiry_id: id(enq), lot_id: id(lot), institution_id: id(m.inst.id), district_id: D, qty_t: m.qty, note: SAMPLE_NOTE },
        `exists (select 1 from mkt.enquiries y where y.id = '${enq}'::uuid)`);
    });
  }
}

// ---------------------------------------------------------------------------------------------
// Data Exchange: one committed demo batch in the history (rollback refused by design)
// ---------------------------------------------------------------------------------------------
function exchange(b: Block, inst: ReturnType<typeof institutions>): void {
  b.comment('Data Exchange: one committed demo batch (SHG register) in the history. Its rows point at demo SHGs with target_row_version -1,');
  b.comment('so the import rollback refuses it ("records changed"); the demo pack is removed with remove.sql, not by rollback.');
  const k = 'exchange:batch:01';
  const file = `demo-sample-shg-register-${b.lgd}.csv`;
  const sha = createHash('sha256').update(`serp-demo:${b.key(k)}`).digest('hex');
  const headers = ['SHG code', 'SHG name', 'Village', 'Members', 'Members as of'];
  const mapping = { official_code: 'SHG code', name_en: 'SHG name', village: 'Village', members_count: 'Members', members_as_of: 'Members as of' };
  const rows = inst.shg.slice(0, 6);
  const batch = b.row('exchange', 'exchange.import_batches', k, {
    district_id: D, template_code: 'inst.shg', external_system: 'district_register', file_name: file, file_kind: 'csv', file_sha256: sha,
    file_bytes: 1024, sheet_name: null, headers: jsonb(headers), mapping: jsonb(mapping), status: 'uploaded', row_count: rows.length, counts: jsonb({}),
  }, `exists (select 1 from exchange.templates t where t.code = 'inst.shg' and t.record_status = 'active') and exists (select 1 from exchange.external_systems s where s.code = 'district_register' and s.record_status = 'active')`);
  rows.forEach((s, i) => {
    const n = pad(i + 1, 3);
    const rawCells = { 'SHG code': `DEMO-${b.lgd}-SHG-${n}`, 'SHG name': `Demo SHG ${n} (sample)`, Village: 'Sample village (demo)', Members: '12', 'Members as of': 'sample' };
    b.row('exchange', 'exchange.import_rows', `${k}:row:${n}`, {
      batch_id: id(batch), district_id: D, geo_unit_id: inst.shgVillage.get(s.id)!, row_no: i + 1, raw: jsonb(rawCells),
      mapped: jsonb({ official_code: rawCells['SHG code'], name_en: rawCells['SHG name'], members_count: '12' }), errors: jsonb([]), match_kind: 'none',
      action: 'insert', committed_action: 'inserted', target_id: id(s.id), target_row_version: -1,
    }, `exists (select 1 from exchange.import_batches y where y.id = '${batch}'::uuid and y.status = 'uploaded')`);
  });
  b.sql(`  update exchange.import_batches set status = 'validated', counts = '{"insert": ${rows.length}}'::jsonb where id = '${batch}'::uuid and status = 'uploaded';`);
  b.sql(`  update exchange.import_batches set status = 'committed', counts = '{"insert": ${rows.length}, "inserted": ${rows.length}, "updated": 0, "skipped": 0}'::jsonb where id = '${batch}'::uuid and status = 'validated';`);
}

// ---------------------------------------------------------------------------------------------
// Schemes: enabled programmes (tagged), district and mandal targets for the current FY (some verified)
// ---------------------------------------------------------------------------------------------
function schemes(b: Block, rand: () => number): void {
  const L = b.lgd;
  b.comment('Schemes: enable demo programmes for the district (only where no row exists; tagged in settings) and set FY targets.');
  b.sql(`  insert into proj.programme_districts (district_id, programme_id, status, note_en, settings)
  select v_d, p.id, 'enabled', 'Enabled by the demo data pack (sample)', jsonb_build_object('demo_source_record_id', 'demo:${L}:scheme:' || p.code)
    from proj.programmes p
   where p.id = any (v_prog || v_credit)
     and not exists (select 1 from proj.programme_districts y where y.district_id = v_d and y.programme_id = p.id);`);
  b.counts['schemes'] = (b.counts['schemes'] ?? 0) + 6;
  const progs: { ref: string; inr: boolean }[] = [
    { ref: 'v_prog[1]', inr: false }, { ref: 'v_prog[2]', inr: false }, { ref: 'v_prog[3]', inr: false }, { ref: 'v_prog[4]', inr: false },
    { ref: 'v_credit[1]', inr: true }, { ref: 'v_credit[2]', inr: true },
  ];
  progs.forEach((p, i) => {
    const district = p.inr ? intBetween(rand, 500, 3000) / 100 : intBetween(rand, 20, 60) * 10;
    b.row('schemes', 'proj.targets', `target:${pad(i + 1, 2)}:district`, {
      district_id: D, geo_unit_id: null, programme_id: raw(p.ref), financial_year: raw('v_fy'), quarter: null, target_value: district,
      unit: p.inr ? 'inr_crore' : 'count', source_note_en: `Demo target — ${SAMPLE_NOTE.toLowerCase()}, not an official target.`, source_note_te: `డెమో లక్ష్యం — ${SAMPLE_NOTE_TE}`,
      trust_level: i % 2 === 0 ? 'verified' : 'reported', verified_at: i % 2 === 0 ? raw('now()') : null,
    }, `${p.ref} is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = ${p.ref} and y.geo_unit_id is null and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null)`);
    if (i < 2) {
      for (let m = 1; m <= MANDALS; m++) {
        b.row('schemes', 'proj.targets', `target:${pad(i + 1, 2)}:mandal:${m}`, {
          district_id: D, geo_unit_id: M(m), programme_id: raw(p.ref), financial_year: raw('v_fy'), quarter: null, target_value: Math.round(district / MANDALS),
          unit: 'count', source_note_en: `Demo target — ${SAMPLE_NOTE.toLowerCase()}, not an official target.`, source_note_te: `డెమో లక్ష్యం — ${SAMPLE_NOTE_TE}`,
          trust_level: m % 2 === 1 ? 'verified' : 'reported', verified_at: m % 2 === 1 ? raw('now()') : null,
        }, `${p.ref} is not null and not exists (select 1 from proj.targets y where y.district_id = v_d and y.programme_id = ${p.ref} and y.geo_unit_id = v_m[${m}] and y.financial_year = v_fy and y.quarter is null and y.deleted_at is null)`);
      }
    }
  });
}

// ---------------------------------------------------------------------------------------------
// Dashboard: reported demo figures for a district that has no SERP reference figure (method aggregate rows only)
// ---------------------------------------------------------------------------------------------
function figures(b: Block): void {
  const L = b.lgd;
  b.comment('Dashboard: only for a district WITHOUT reference figures, one reported "Demo" figure per indicator key the dashboards use');
  b.comment('(every key that has a figure for the state or another district, plus every indicator without breakdown). Counts that the');
  b.comment('Institution Registry can give are the demo register counts; the rest are fictional values derived from the key.');
  b.sql(`  if not v_has_ref then
    insert into proj.aggregate_reports (district_id, indicator_code, programme_id, sector_code, value, target_value, achieved_value, unit,
                                        as_of, period_label, captured_on, source_note_en, source_note_te, trust_level, verified_at,
                                        source_system, source_record_id)
    select v_d, k.code, k.programme_id, k.sector_code,
           case when k.shape = 'value' then k.v end,
           case when k.shape = 'pair' then k.t end,
           case when k.shape = 'pair' then k.a end,
           k.unit, v_today - 3, 'FY ' || v_fy || ' (demo)', v_today,
           'Demo figure — ${SAMPLE_NOTE.toLowerCase()}, not an official figure.', 'డెమో సంఖ్య — ${SAMPLE_NOTE_TE}, అధికారిక సంఖ్య కాదు.',
           case when k.h % 3 = 0 then 'verified'::core.trust_level else 'reported'::core.trust_level end,
           case when k.h % 3 = 0 then now() end,
           'demo', k.src
      from (
        select x.*, 'demo:${L}:figure:' || x.code || ':' || coalesce(pr.code, '-') || ':' || coalesce(x.sector_code, '-') as src,
               case
                 when x.unit = 'percent' then (40 + x.h % 55)::numeric
                 when x.unit = 'inr_crore' then round((50 + x.h % 2000) / 100.0, 2)
                 when x.reg is not null then x.reg
                 else (20 + x.h % 480)::numeric
               end as v,
               case when x.unit = 'percent' then (60 + x.h % 40)::numeric
                    when x.unit = 'inr_crore' then round((200 + x.h % 2000) / 100.0, 2)
                    else (100 + x.h % 900)::numeric end as t,
               case when x.unit = 'percent' then round((60 + x.h % 40) * (40 + x.h % 55) / 100.0)
                    when x.unit = 'inr_crore' then round((200 + x.h % 2000) / 100.0 * (40 + x.h % 55) / 100.0, 2)
                    else round((100 + x.h % 900) * (40 + x.h % 55) / 100.0) end as a
          from (
            select i.code, i.unit, i.shape, kk.programme_id, kk.sector_code,
                   abs(hashtext('${L}:' || i.code || ':' || coalesce((select p2.code from proj.programmes p2 where p2.id = kk.programme_id), '-') || ':' || coalesce(kk.sector_code, '-'))::bigint) as h,
                   case
                     when exists (select 1 from inst.institution_types t where t.count_indicator_code = i.code)
                       then (select count(*)::numeric from inst.institutions s join inst.institution_types t on t.code = s.type_code
                              where s.district_id = v_d and s.source_system = 'demo' and s.status = 'active' and t.count_indicator_code = i.code)
                     when exists (select 1 from inst.institution_types t where t.members_indicator_code = i.code)
                       then (select coalesce(sum(sd.members_count), 0)::numeric from inst.shg_details sd join inst.institutions s on s.id = sd.institution_id
                              where s.district_id = v_d and s.source_system = 'demo' and s.status = 'active')
                   end as reg
              from (
                select r.indicator_code, r.programme_id, r.sector_code
                  from proj.aggregate_reports r
                 where r.geo_unit_id is null and r.deleted_at is null and r.record_status = 'active' and r.source_system <> 'demo'
                union
                select i2.code, null::uuid, null::text from config.indicators i2 where i2.dimension = 'none'
              ) kk
              join config.indicators i on i.code = kk.indicator_code and i.deleted_at is null and i.record_status = 'active'
             where (i.dimension = 'programme') = (kk.programme_id is not null)
               and (i.dimension = 'sector') = (kk.sector_code is not null)
          ) x
          left join proj.programmes pr on pr.id = x.programme_id
      ) k
     where not exists (select 1 from proj.aggregate_reports y where y.source_system = 'demo' and y.source_record_id = k.src);
  end if;`);
}

// ---------------------------------------------------------------------------------------------
// The district block
// ---------------------------------------------------------------------------------------------
export function districtBlock(lgd: string): LoadResult {
  const b = new Block(lgd);
  const rand = prng(`serp-demo:${lgd}`);
  const inst = institutions(b, rand);
  const chcs = centres(b, rand, inst);
  const ifcs = clusters(b, rand, inst);
  projects(b, rand, inst, chcs, ifcs);
  market(b, inst);
  exchange(b, inst);
  schemes(b, rand);
  figures(b);

  const header = `-- ===========================================================================================
-- District with LGD code ${lgd}
-- ===========================================================================================
do $demo$
declare
  v_d        uuid;
  v_dcode    text;
  v_root     uuid;
  v_today    date := (now() at time zone 'Asia/Kolkata')::date;
  v_qstart   date := date_trunc('quarter', (now() at time zone 'Asia/Kolkata'))::date;
  v_fy       text;
  v_m        uuid[];
  v_v        uuid[] := '{}'::uuid[];
  v_tmp      uuid[];
  v_prog     uuid[];
  v_credit   uuid[];
  v_c        uuid[];
  v_ck       text[];
  v_type_fac uuid;
  v_type_ent uuid;
  v_owner    uuid;
  v_reviewer uuid;
  v_has_ref  boolean;
  v_public   boolean := coalesce(current_setting('serp.demo_with_public', true), '') = 'on';
begin
  select d.id, d.code into v_d, v_dcode from core.districts d where d.lgd_code = ${sqlString(lgd)} and d.deleted_at is null;
  if v_d is null then
    raise notice 'demo: no district with LGD code % in core.districts; skipped', ${sqlString(lgd)};
    return;
  end if;
  v_fy := proj.financial_year_of(v_today);
  select g.id into v_root from geo.geo_units g
   where g.district_id = v_d and g.level = 'district' and g.valid_to is null and g.deleted_at is null limit 1;
  -- The first ${MANDALS} current mandals by LGD code (the same order the local demo users use for the APM's mandal).
  select array_agg(x.id order by x.lgd_code, x.code) into v_m
    from (select g.id, g.lgd_code, g.code from geo.geo_units g
           where g.district_id = v_d and g.level = 'mandal' and g.valid_to is null and g.deleted_at is null
           order by g.lgd_code, g.code limit ${MANDALS}) x;
  if v_root is null or coalesce(array_length(v_m, 1), 0) < ${MANDALS} then
    raise notice 'demo: district % has no district unit or fewer than ${MANDALS} mandals; skipped', v_dcode;
    return;
  end if;
  -- ${VILLAGES} villages per chosen mandal (repeated when a mandal has fewer; the mandal itself when it has none).
  for i in 1 .. ${MANDALS} loop
    select coalesce(array_agg(x.id order by x.lgd_code, x.code), '{}'::uuid[]) into v_tmp
      from (select g.id, g.lgd_code, g.code from geo.geo_units g, geo.geo_units m
             where m.id = v_m[i] and g.district_id = v_d and g.level = 'village' and g.valid_to is null and g.deleted_at is null
               and g.path operator(extensions.<@) m.path
             order by g.lgd_code, g.code limit ${VILLAGES}) x;
    if coalesce(array_length(v_tmp, 1), 0) = 0 then v_tmp := array[v_m[i]]; end if;
    for j in 1 .. ${VILLAGES} loop
      v_v := v_v || v_tmp[1 + ((j - 1) % array_length(v_tmp, 1))];
    end loop;
  end loop;
  -- Programmes with a measure (configuration): two per strategic-target category and the first two credit fund lines.
  select array_agg(x.id order by x.category_code, x.sort_order, x.code) into v_prog
    from (select p.id, p.category_code, p.sort_order, p.code,
                 row_number() over (partition by p.category_code order by p.sort_order, p.code) as rn
            from proj.programmes p
           where p.deleted_at is null and p.record_status = 'active' and p.measure_indicator_code is not null
             and p.category_code like 'strategic\\_target.%') x
   where x.rn <= 2;
  select array_agg(x.id order by x.sort_order, x.code) into v_credit
    from (select p.id, p.sort_order, p.code from proj.programmes p
           where p.deleted_at is null and p.record_status = 'active' and p.measure_indicator_code is not null
             and p.category_code = 'credit.fund_source'
           order by p.sort_order, p.code limit 2) x;
  v_prog := coalesce(v_prog, '{}'::uuid[]);
  v_credit := coalesce(v_credit, '{}'::uuid[]);
  -- Commodities: the demo ones when the register had no real entry, else the first active ones.
  select array_agg(x.id order by x.ord), array_agg(x.kind order by x.ord) into v_c, v_ck
    from (select c.id, c.kind, row_number() over (order by (c.source_system = 'demo') desc, c.sort_order, c.code) as ord
            from mkt.commodities c where c.deleted_at is null and c.record_status = 'active'
           order by (c.source_system = 'demo') desc, c.sort_order, c.code limit 3) x;
  if coalesce(array_length(v_c, 1), 0) between 1 and 2 then
    v_c := array[v_c[1], v_c[coalesce(array_length(v_c, 1), 1)], v_c[1]];
    v_ck := array[v_ck[1], v_ck[coalesce(array_length(v_ck, 1), 1)], v_ck[1]];
  end if;
  v_c := coalesce(v_c, '{}'::uuid[]);
  v_ck := coalesce(v_ck, '{}'::text[]);
  -- The two seeded project types (state templates, latest published version).
  select t.id into v_type_fac from proj.project_types t
   where t.code = 'generic.facility_project' and t.status = 'published' and t.deleted_at is null and (t.district_id is null or t.district_id = v_d)
   order by t.version desc limit 1;
  select t.id into v_type_ent from proj.project_types t
   where t.code = 'ent.women_entrepreneurs' and t.status = 'published' and t.deleted_at is null and (t.district_id is null or t.district_id = v_d)
   order by t.version desc limit 1;
  -- People for assignments: someone who already holds a current role in the district with the permission (never created here).
  select a.user_id into v_owner
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'proj.project.update'
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
   order by a.created_at, a.user_id limit 1;
  select a.user_id into v_reviewer
    from iam.user_assignments a
    join iam.role_permissions rp on rp.role_id = a.role_id and rp.deleted_at is null and rp.permission_code = 'proj.event.review'
   where a.district_id = v_d and a.deleted_at is null and a.valid_from <= v_today and (a.valid_to is null or a.valid_to > v_today)
     and a.user_id is distinct from v_owner
   order by a.created_at, a.user_id limit 1;
  v_has_ref := exists (select 1 from proj.aggregate_reports r where r.district_id = v_d and r.trust_level = 'reference' and r.deleted_at is null);
`;
  const footer = `
  -- The portal shows the demo banner for this district while this setting is true.
  insert into core.settings (key, district_id, value, description)
  values ('demo.data.present', v_d, 'true'::jsonb, 'Demo data pack loaded for this district (sample data for demonstration; removed with supabase/demo/remove.sql).')
  on conflict on constraint settings_key_district_uniq do update set value = 'true'::jsonb, deleted_at = null
   where core.settings.value is distinct from 'true'::jsonb or core.settings.deleted_at is not null;

  raise notice 'demo: loaded for district % (LGD ${lgd})', v_dcode;
end
$demo$;
`;
  return { sql: header + b.lines.join('\n') + '\n' + footer, counts: b.counts };
}

/** State-level demo commodities, created only when the commodity register holds no real (non-demo) active entry. */
export function commoditiesBlock(): string {
  const list = [
    { key: 'commodity:millets', code: 'demo_millets', kind: 'produce', en: 'Demo commodity — millets (sample)', te: 'డెమో సరుకు — చిరుధాన్యాలు (నమూనా)', sort: 9001 },
    { key: 'commodity:turmeric', code: 'demo_turmeric', kind: 'produce', en: 'Demo commodity — turmeric (sample)', te: 'డెమో సరుకు — పసుపు (నమూనా)', sort: 9002 },
    { key: 'commodity:honey', code: 'demo_honey', kind: 'product', en: 'Demo commodity — forest honey (sample)', te: 'డెమో సరుకు — అడవి తేనె (నమూనా)', sort: 9003 },
  ];
  const rows = list.map((c) => insertIfMissing('mkt.commodities', demoId(`state:${c.key}`), {
    code: c.code, kind: c.kind, name_en: c.en, name_te: c.te, source_note: `${SAMPLE_NOTE} (not from any official list)`, sort_order: c.sort,
    source_system: 'demo', source_record_id: `demo:state:${c.key}`,
  }, `not exists (select 1 from mkt.commodities y where y.code = ${sqlString(c.code)} and y.deleted_at is null)`).replaceAll('\n  ', '\n    ').replace(/^ {2}/, '    '));
  return `-- ===========================================================================================
-- State: demo commodities (only while the register has no real active entry)
-- ===========================================================================================
do $demo$
begin
  if not exists (select 1 from mkt.commodities c where c.deleted_at is null and c.record_status = 'active' and c.source_system <> 'demo') then
${rows.join('\n')}
  end if;
end
$demo$;
`;
}
