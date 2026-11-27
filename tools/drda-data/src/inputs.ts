import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseCsv } from '@serp/seed-gen';
import { z } from 'zod';

/**
 * Inputs of a DRDA data batch (supabase/data/drda/<district>/<date>/): reviewed JSON transcribed from the DRDA's own
 * documents, validated here. No district, mandal or scheme is named in code: the district is an LGD code in
 * documents.json, mandals are resolved through the batch's reviewed name table, villages by LGD code.
 */

const here = dirname(fileURLToPath(import.meta.url));
export const repoRoot = resolve(here, '..', '..', '..');
export const dataRoot = join(repoRoot, 'supabase', 'data', 'drda');

const word = z.string().regex(/^[a-z][a-z0-9_]*$/);
const code = z.string().regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/);
const lgd = z.string().regex(/^[0-9]+$/);
const day = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);
const text = (max: number) => z.string().min(1).max(max);
const strict = <T extends z.ZodRawShape>(shape: T) => z.object(shape).strict();

export const DocumentsFile = z.object({
  batch: strict({
    id: z.string().regex(/^[a-z0-9-]+$/),
    source_system: word,
    district_lgd_code: lgd,
    submitted_on: day,
    captured_on: day,
    as_of: day,
    financial_year: z.string().regex(/^\d{4}-\d{2}$/),
    submitted_by_en: text(200),
  }),
  documents: z.record(word, strict({
    section: text(40),
    file_kind: z.enum(['xls', 'xlsx', 'doc', 'docx', 'pdf']),
    source_en: text(400),
    source_te: text(600),
    period_label: text(120),
  })),
});

export const MandalNamesFile = z.object({
  district_lgd_code: lgd,
  names: z.array(strict({
    as_written: text(80),
    lgd_code: lgd,
    match: z.enum(['exact', 'spelling', 'short', 'lineage', 'combined']),
    note: text(600).optional(),
  })).min(1),
});

const figure = strict({
  document: word,
  sheet: text(80).optional(),
  mandal: text(80).nullable(),
  indicator: code,
  programme: code.optional(),
  value: z.number().nonnegative().optional(),
  target: z.number().nonnegative().optional(),
  achieved: z.number().nonnegative().optional(),
  source_lakh: z.union([z.number(), z.array(z.number())]).optional(),
  precedence: z.number().int().min(0).max(9).optional(),
  flag: z.enum(['sources_disagree', 'needs_reconciliation']).optional(),
  flag_note: text(1000).optional(),
  period_label: text(120).optional(),
  note_en: text(600).optional(),
  blank_cells: z.boolean().optional(),
}).refine((f) => (f.value !== undefined) !== (f.target !== undefined && f.achieved !== undefined), 'give either value or target + achieved')
  .refine((f) => (f.flag === undefined) === (f.flag_note === undefined), 'a quality flag needs its note');
export const FiguresFile = z.object({ figures: z.array(figure).min(1) });
export type Figure = z.infer<typeof figure>;

const target = strict({
  document: word,
  programme: code,
  mandal: text(80).nullable(),
  value: z.number().nonnegative(),
  source_lakh: z.number().optional(),
});
export const TargetsFile = z.object({ targets: z.array(target) });
export type Target = z.infer<typeof target>;

const village = strict({
  as_written: text(80),
  lgd_code: lgd.nullable(),
  lgd_name: text(120).nullable(),
  match: z.enum(['exact', 'spelling', 'abbreviation', 'unmatched']),
  note: text(400).optional(),
}).refine((v) => (v.match === 'unmatched') === (v.lgd_code === null), 'unmatched villages have no LGD code, matched ones do');

export const RegistersFile = z.object({
  ms: z.array(strict({ key: z.string().regex(/^ms-\d{2}$/), mandal: text(80), name_en: text(200) })),
  fpos: z.array(strict({
    key: z.string().regex(/^fpo-\d{2}$/),
    mandal: text(80),
    name_en: text(200),
    year_of_formation: z.string().regex(/^\d{4}-\d{2}$/),
    registration_number: text(60),
    gst_number: z.string().regex(/^[0-9A-Z]{15}$/).nullable(),
    total_groups: z.number().int().nonnegative(),
    total_members: z.number().int().nonnegative(),
    commodity_as_written: text(120),
    commodities: z.array(text(40)).max(20),
    commodity_unmapped: z.array(z.string()).optional(),
  })),
  ifc_clusters: z.array(strict({
    key: z.string().regex(/^ifc-\d{2}$/),
    cluster_code: z.string().regex(/^[A-Za-z0-9][A-Za-z0-9/_.-]{0,39}$/),
    name_en: text(200),
    phase: z.enum(['I', 'II', 'III']),
    phase_as_written: text(10),
    mandal: text(80),
    villages_as_written: text(400),
    villages: z.array(village).min(1),
    mahila_kisans: z.number().int().nonnegative(),
  })),
  chc_centres: z.array(strict({
    key: z.string().regex(/^chc-\d{2}$/),
    mandal: text(80),
    status: z.enum(['proposed', 'operational']),
    equipment: z.array(strict({ as_written: text(60), equipment_type: word, count: z.number().int().min(0).max(20) })),
  })),
});
export type Registers = z.infer<typeof RegistersFile>;

export const CommoditiesFile = z.object({
  commodities: z.array(strict({
    code: z.string().regex(/^[a-z][a-z0-9_]{1,39}$/),
    name_en: text(120),
    name_te: text(160),
    as_written: z.array(text(60)).min(1),
  })),
});

const translation = strict({ title: text(200), summary: text(500).optional(), body: text(50000) });
export const PagesFile = z.object({
  pages: z.array(strict({
    key: z.string().regex(/^[a-z0-9-]+$/),
    document: word,
    kind: z.enum(['page', 'scheme', 'policy']),
    slug: z.string().regex(/^[a-z0-9]+(-[a-z0-9]+)*$/).max(80),
    category: word.nullable(),
    sort_order: z.number().int(),
    en: translation.optional(),
    te: translation.optional(),
  }).refine((p) => p.en || p.te, 'a page needs a translation')),
});

/** Product catalogue drafts (content.products, DATABASE_DESIGN §10.3): names as the DRDA wrote them, categories assigned by review. */
export const ProductsFile = z.object({
  document: word,
  products: z.array(strict({
    serial: z.number().int().positive(),
    name_en: text(200),
    category: z.string().regex(/^[a-z][a-z0-9_]{0,39}$/),
    name_te: text(200).optional(),
    slug: z.string().regex(/^[a-z0-9]+(-[a-z0-9]+)*$/).max(80).optional(),
    review_note: text(600).optional(),
  })),
});
export type ProductDraft = z.infer<typeof ProductsFile>['products'][number];

export interface GeoRow { lgd: string; name: string; parent: string }

export interface BatchInputs {
  dir: string;
  relDir: string;
  documents: z.infer<typeof DocumentsFile>;
  mandalNames: z.infer<typeof MandalNamesFile>;
  figures: Figure[];
  targets: Target[];
  registers: Registers;
  commodities: z.infer<typeof CommoditiesFile>['commodities'];
  pages: z.infer<typeof PagesFile>['pages'];
  /** Product drafts (products.json; optional: a batch without one loads no product). */
  products: { document: string; products: ProductDraft[] };
  /** Category keys of the seeded platform list (supabase/seed/data/settings.json public_site.product_categories). */
  productCategories: Set<string>;
  /** LGD mandals and villages of the batch district, from the district pack (districts/<key>/geography). */
  mandals: Map<string, GeoRow>;
  villages: Map<string, GeoRow>;
  /** Codes in the seed registries (supabase/seed/data), to fail early on an unknown code. */
  indicatorCodes: Map<string, { unit: string; shape: string; dimension: string }>;
  programmeCodes: Set<string>;
}

const readJson = <T>(schema: z.ZodType<T>, file: string): T => {
  try {
    return schema.parse(JSON.parse(readFileSync(file, 'utf8')));
  } catch (error) {
    throw new Error(`${relative(repoRoot, file)}: ${(error as Error).message}`, { cause: error });
  }
};

/** Every batch directory (one holding documents.json) under supabase/data/drda. */
export function batchDirs(root = dataRoot): string[] {
  if (!existsSync(root)) return [];
  const out: string[] = [];
  const walk = (dir: string) => {
    if (existsSync(join(dir, 'documents.json'))) out.push(dir);
    for (const e of readdirSync(dir, { withFileTypes: true })) if (e.isDirectory()) walk(join(dir, e.name));
  };
  walk(root);
  return out.sort();
}

/** The district pack whose mandals.csv carries the LGD district code. */
function districtGeography(districtLgd: string): { mandals: Map<string, GeoRow>; villages: Map<string, GeoRow> } {
  const root = join(repoRoot, 'districts');
  for (const key of readdirSync(root)) {
    const mf = join(root, key, 'geography', 'mandals.csv');
    if (!existsSync(mf)) continue;
    const mandalRows = parseCsv(readFileSync(mf, 'utf8'));
    if (mandalRows[0]?.district_lgd_code !== districtLgd) continue;
    const mandals = new Map(mandalRows.map((r) => [r.lgd_code as string, { lgd: r.lgd_code as string, name: r.name as string, parent: districtLgd }]));
    const villageRows = parseCsv(readFileSync(join(root, key, 'geography', 'villages.csv'), 'utf8'));
    const villages = new Map(villageRows.map((r) => [r.lgd_code as string, { lgd: r.lgd_code as string, name: r.name as string, parent: r.mandal_lgd_code as string }]));
    return { mandals, villages };
  }
  throw new Error(`no district pack (districts/*/geography) for LGD district ${districtLgd}`);
}

export function loadBatch(dir: string): BatchInputs {
  const documents = readJson(DocumentsFile, join(dir, 'documents.json'));
  const mandalNames = readJson(MandalNamesFile, join(dir, 'mandal_names.json'));
  if (mandalNames.district_lgd_code !== documents.batch.district_lgd_code) throw new Error('mandal_names.json: district differs from documents.json');
  const geo = districtGeography(documents.batch.district_lgd_code);
  const seedData = join(repoRoot, 'supabase', 'seed', 'data');
  const indicators = (JSON.parse(readFileSync(join(seedData, 'indicators.json'), 'utf8')) as {
    indicators: { code: string; unit: string; shape?: string; dimension?: string }[];
  }).indicators;
  const programmes = (JSON.parse(readFileSync(join(seedData, 'programmes.json'), 'utf8')) as { programmes: { code: string }[] }).programmes;
  const settings = (JSON.parse(readFileSync(join(seedData, 'settings.json'), 'utf8')) as { settings: { key: string; value: unknown }[] }).settings;
  const categories = settings.find((x) => x.key === 'public_site.product_categories')?.value;
  const productsFile = join(dir, 'products.json');
  return {
    dir,
    relDir: relative(repoRoot, dir).split('\\').join('/'),
    documents,
    mandalNames,
    figures: readJson(FiguresFile, join(dir, 'figures.json')).figures,
    targets: readJson(TargetsFile, join(dir, 'targets.json')).targets,
    registers: readJson(RegistersFile, join(dir, 'registers.json')),
    commodities: readJson(CommoditiesFile, join(dir, 'commodities.json')).commodities,
    pages: readJson(PagesFile, join(dir, 'pages.json')).pages,
    products: existsSync(productsFile) ? readJson(ProductsFile, productsFile) : { document: '', products: [] },
    productCategories: new Set(Array.isArray(categories) ? categories.map((c) => String((c as { key?: unknown }).key)) : []),
    mandals: geo.mandals,
    villages: geo.villages,
    indicatorCodes: new Map(indicators.map((i) => [i.code, { unit: i.unit, shape: i.shape ?? 'value', dimension: i.dimension ?? 'none' }])),
    programmeCodes: new Set(programmes.map((p) => p.code)),
  };
}

/** Letters only, lower case: BADANGI = Badangi, "L KOTA" = "L Kota". */
export const nameKey = (s: string) => s.toLowerCase().replace(/[^a-z]/g, '');

/** Resolves a mandal name as written through the reviewed table; throws (never guesses) when it is missing. */
export function mandalResolver(inputs: BatchInputs): (written: string) => GeoRow {
  const table = new Map<string, string>();
  for (const n of inputs.mandalNames.names) {
    const k = nameKey(n.as_written);
    const prev = table.get(k);
    if (prev && prev !== n.lgd_code) throw new Error(`mandal_names.json: "${n.as_written}" maps to two mandals`);
    if (!inputs.mandals.has(n.lgd_code)) throw new Error(`mandal_names.json: ${n.lgd_code} is not an LGD mandal of the district`);
    table.set(k, n.lgd_code);
  }
  return (written: string) => {
    const code = table.get(nameKey(written));
    if (!code) throw new Error(`mandal "${written}" is not in mandal_names.json (add a reviewed mapping; nothing is guessed)`);
    return inputs.mandals.get(code) as GeoRow;
  };
}
