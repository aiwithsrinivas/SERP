import type { InstOverview, InstRecord, InstType } from '@serp/db/institutions';

/**
 * Presentation rules of the Institution Registry (pure, unit-tested). Buttons follow PERMISSION CODES held in the district
 * (portal.my_context) and the per-record flags of portal.inst_get, never role names; the type structure comes from
 * configuration (inst.institution_types). Hiding is not security: every action is decided again in the database.
 */
export const INST_PERMISSIONS = {
  read: 'inst.institution.read',
  create: 'inst.institution.create',
  update: 'inst.institution.update',
  verify: 'inst.institution.verify',
} as const;

export const EXCHANGE_PERMISSIONS = {
  read: 'exchange.import.read',
  run: 'exchange.import.run',
  commit: 'exchange.import.commit',
} as const;

/**
 * The federation pyramid from configuration: types without parents at the top, then every type that is `member_of` a type
 * already in the chain (breadth first, by sort order). Types that are only promoted or that federate into a producer
 * organisation (FPO, FPG) are not part of it and are listed as producer organisations.
 */
export function federationChain(types: readonly InstType[]): { chain: InstType[]; others: InstType[] } {
  const sorted = [...types].sort((a, b) => a.sort_order - b.sort_order);
  const chain: InstType[] = sorted.filter((t) => t.parent_types.length === 0);
  let grew = true;
  while (grew) {
    grew = false;
    for (const t of sorted) {
      if (chain.includes(t)) continue;
      if (t.parent_types.some((p) => p.link_kind === 'member_of' && chain.some((c) => c.code === p.type))
          && !t.parent_types.some((p) => p.link_kind === 'promoted_by')) {
        chain.push(t);
        grew = true;
      }
    }
  }
  chain.sort((a, b) => a.sort_order - b.sort_order);
  return { chain, others: sorted.filter((t) => !chain.includes(t)) };
}

export function typeCount(overview: InstOverview, code: string): InstOverview['types'][number] | null {
  return overview.types.find((t) => t.type_code === code) ?? null;
}

export function totalRecords(overview: InstOverview): number {
  return overview.types.reduce((n, t) => n + t.total, 0);
}

/** Average completeness over every record (weighted by records per type), or null when there is none. */
export function averageCompleteness(overview: InstOverview): number | null {
  const withRecords = overview.types.filter((t) => t.total > 0 && t.avg_completeness !== null);
  const n = withRecords.reduce((s, t) => s + t.total, 0);
  if (n === 0) return null;
  return Math.round(withRecords.reduce((s, t) => s + (t.avg_completeness ?? 0) * t.total, 0) / n);
}

/** Completeness rules of the record's type that are not met yet (labels: institutions.rules.*). */
export function unmetRules(type: InstType, record: InstRecord): string[] {
  const met: Record<string, boolean> = {
    name_te: Boolean(record.name_te),
    official_code: Boolean(record.official_code),
    formed_on: Boolean(record.formed_on),
    geo_lowest: record.geo.level === type.geo_levels[0],
    parent: record.parents.length > 0,
    registration: record.registrations > 0,
    details: type.details_kind === 'shg' ? record.details?.members_count != null
      : type.details_kind === 'fpo' ? record.fpo?.shareholders_count != null : false,
  };
  return type.completeness_rules.filter((r) => !met[r]);
}

/** Verify / take back buttons on a record: permission and state, plus never one's own last change (the database checks it too). */
export function verifyOptions(record: Pick<InstRecord, 'trust_level' | 'own_last_change' | 'can'>): { verify: boolean; unverify: boolean; ownChange: boolean } {
  const verified = record.trust_level === 'verified';
  return {
    verify: record.can.verify && !verified && !record.own_last_change,
    unverify: record.can.verify && verified,
    ownChange: record.can.verify && !verified && record.own_last_change,
  };
}

/** The place levels a form offers for a type: district (when the type allows it), mandal, village. */
export function placeLevels(type: Pick<InstType, 'geo_levels'>): ('district' | 'mandal' | 'village')[] {
  const out: ('district' | 'mandal' | 'village')[] = [];
  if (type.geo_levels.includes('district')) out.push('district');
  if (type.geo_levels.some((l) => l === 'mandal' || l === 'cluster')) out.push('mandal');
  if (type.geo_levels.some((l) => l === 'village' || l === 'habitation')) out.push('village');
  return out;
}

/** Tone of a completeness value against the district threshold. */
export function completenessTone(pct: number, threshold: number): 'ok' | 'warn' | 'bad' {
  if (pct >= 100) return 'ok';
  return pct < threshold ? 'bad' : 'warn';
}
