import { demoId, insertIfMissing, raw, type Val } from './sql.ts';

/** Shared builder of one district block of supabase/demo/load.sql (used by load.ts and wave3.ts). */

export interface DistrictCounts {
  [module: string]: number;
}

export interface LoadResult {
  sql: string;
  counts: DistrictCounts;
}

export const SAMPLE_NOTE = 'Sample data for demonstration';
export const SAMPLE_NOTE_TE = 'ప్రదర్శన కోసం నమూనా డేటా';
export const MANDALS = 4;
export const VILLAGES = 6;
export const VOS_PER_MANDAL = 3;
export const SHGS_PER_VO = 4;

/** Per-district statement builder. */
export class Block {
  readonly lines: string[] = [];
  readonly counts: DistrictCounts = {};
  readonly lgd: string;
  /** full = every module; limited = no federation above VO, FPO/FPG, CHC, IFC or scheme targets (real data is loaded there). */
  readonly full: boolean;
  constructor(lgd: string, full: boolean) {
    this.lgd = lgd;
    this.full = full;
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

export const M = (i: number) => raw(`v_m[${i}]`);
export const V = (mandal: number, j: number) => raw(`v_v[${(mandal - 1) * VILLAGES + j}]`);
export const D = raw('v_d');
export const ROOT = raw('v_root');
export const ago = (days: number) => raw(`(v_today - ${days})`);
/** A moment on a past IST day, as timestamptz. */
export const at = (days: number, hour = 11) => raw(`(((v_today - ${days})::timestamp + interval '${hour} hours') at time zone 'Asia/Kolkata')`);
export const id = (uuid: string) => raw(`'${uuid}'::uuid`);
