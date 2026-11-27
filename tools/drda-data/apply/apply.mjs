#!/usr/bin/env node
// Applies (or removes) a DRDA data batch to a PostgreSQL database: the generated load.sql / remove.sql of
// supabase/data/drda/<district>/<date>/, and, with --load, the success-story DRAFTS read from the DRDA's local source
// folder at apply time (they hold personal details, so their text is never committed to the repository).
//
//   DRDA_DATABASE_URL=postgres://...  node apply.mjs --load   [--source "<folder>"] [--no-stories] [--dry-run] [--batch <dir>]
//   DRDA_DATABASE_URL=postgres://...  node apply.mjs --remove [--force] [--dry-run] [--batch <dir>]
//
// The URL is read from the environment and never printed. Optional DRDA_DATABASE_CA_FILE: a CA certificate (PEM) for TLS.
// The source folder can also come from DRDA_SOURCE_DIR. Stories are loaded as drafts with no consent date, so the
// existing rule (content.posts_story_consent) blocks publication until the DRDA records written consent; phone numbers
// and long digit runs (Aadhaar / account numbers) are removed from the text before it is written.
import { createHash } from 'node:crypto';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { dirname, extname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';

const here = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const flag = (name) => args.includes(name);
const option = (name) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : undefined;
};
const fail = (message) => {
  console.error(`apply: ${message}`);
  process.exit(1);
};

const mode = flag('--load') ? 'load' : flag('--remove') ? 'remove' : null;
if (!mode) fail('say --load or --remove (see the header of this file)');
const url = process.env.DRDA_DATABASE_URL;
if (!url) fail('set DRDA_DATABASE_URL (the value is never printed)');

// ---------------------------------------------------------------- the batch
const dataRoot = resolve(here, '..', '..', '..', 'supabase', 'data', 'drda');
function batchDirs(dir) {
  if (!existsSync(dir)) return [];
  const out = existsSync(join(dir, 'documents.json')) ? [dir] : [];
  for (const e of readdirSync(dir, { withFileTypes: true })) if (e.isDirectory()) out.push(...batchDirs(join(dir, e.name)));
  return out;
}
const batchDir = option('--batch') ? resolve(option('--batch')) : (() => {
  const all = batchDirs(dataRoot);
  if (all.length !== 1) fail(`found ${all.length} batches under supabase/data/drda; name one with --batch <dir>`);
  return all[0];
})();
const { batch } = JSON.parse(readFileSync(join(batchDir, 'documents.json'), 'utf8'));
const dryRun = flag('--dry-run');
const sqlOf = (name) => {
  const sql = readFileSync(join(batchDir, name), 'utf8');
  return dryRun ? sql.replace(/\ncommit;\s*$/, '\nrollback;\n') : sql;
};

// ---------------------------------------------------------------- success stories (read at apply time only)
const STORY_FILE = /success[\s_-]*stor(y|ies)/i;
function storyFiles(dir) {
  const out = [];
  for (const e of readdirSync(dir)) {
    const full = join(dir, e);
    if (statSync(full).isDirectory()) out.push(...storyFiles(full));
    else if (STORY_FILE.test(e)) out.push(full);
  }
  return out.sort();
}

/** Removes phone numbers and long digit runs; keeps the label of identity / account / contact lines, drops the value. */
function redact(text) {
  return text
    .split('\n')
    .map((line) => (/(aadhaa?r|account\s*(no|number)|a\/c|ifsc|mobile|phone|contact\s*(no|number)|cell)/i.test(line)
      ? line.replace(/[:\-–]\s*.*$/, ': [removed]').replace(/(?<![0-9])[0-9][0-9\s-]{7,}[0-9](?![0-9])/g, '[removed]')
      : line))
    .join('\n')
    .replace(/(?<![0-9])(?:\+?91[\s-]?)?[6-9][0-9]{9}(?![0-9])/g, '[phone number removed]')
    .replace(/(?<![0-9])[0-9](?:[\s-]?[0-9]){8,17}(?![0-9])/g, '[number removed]');
}

async function extractText(file) {
  const ext = extname(file).toLowerCase();
  if (ext === '.docx') {
    const mammoth = (await import('mammoth')).default;
    return (await mammoth.extractRawText({ path: file })).value;
  }
  if (ext === '.doc') {
    const WordExtractor = (await import('word-extractor')).default;
    return (await new WordExtractor().extract(file)).getBody();
  }
  return null;
}

const tidy = (s) => s.replace(/\r/g, '').replace(/[ \t ]+/g, ' ').split('\n').map((l) => l.trim()).join('\n').replace(/\n{3,}/g, '\n\n').trim();
const telugu = (s) => (s.match(/[ఀ-౿]/g) ?? []).length > (s.match(/[A-Za-z]/g) ?? []).length;

async function storyRows(sourceDir) {
  const rows = [];
  const skipped = [];
  for (const file of storyFiles(sourceDir)) {
    const bytes = readFileSync(file);
    const hash = createHash('sha256').update(bytes).digest('hex').slice(0, 16);
    const raw = await extractText(file);
    if (raw === null) {
      skipped.push(`${extname(file).toLowerCase()} file ${hash} (no text extractor; enter it in the Website Manager)`);
      continue;
    }
    const text = redact(tidy(raw));
    const [first, ...rest] = text.split('\n').filter((l) => l.length > 0);
    if (!first) {
      skipped.push(`file ${hash} (no text)`);
      continue;
    }
    const title = first.slice(0, 300);
    const body = rest.join('\n').replace(/\n(?!\n)/g, '\n\n').slice(0, 20000);
    const te = telugu(text);
    rows.push({
      srid: `${batch.id}:story:${hash}`,
      title_en: te ? 'Success story (Telugu original; English text to be added)' : title,
      body_en: te ? null : body,
      title_te: te ? title : null,
      body_te: te ? body : null,
    });
  }
  return { rows, skipped };
}

// ---------------------------------------------------------------- run
const caFile = process.env.DRDA_DATABASE_CA_FILE;
const client = new pg.Client({ connectionString: url, ...(caFile ? { ssl: { ca: readFileSync(caFile, 'utf8') } } : {}) });
const printReport = (result, label) => {
  const list = Array.isArray(result) ? result : [result];
  const last = [...list].reverse().find((r) => r && r.fields && r.fields.some((f) => f.name === 'step'));
  console.log(`${label}${dryRun ? ' (dry run, rolled back)' : ''}:`);
  for (const r of last?.rows ?? []) console.log(`  ${r.step}: ${r.n}`);
};

try {
  await client.connect();
  if (mode === 'remove') {
    if (flag('--force')) await client.query(`set drda.remove_user_changed = 'on'`);
    printReport(await client.query(sqlOf('remove.sql')), `remove ${batch.id}`);
  } else {
    printReport(await client.query(sqlOf('load.sql')), `load ${batch.id}`);
    const sourceDir = option('--source') ?? process.env.DRDA_SOURCE_DIR;
    if (flag('--no-stories')) {
      console.log('stories: skipped (--no-stories)');
    } else if (!sourceDir || !existsSync(sourceDir)) {
      console.log('stories: skipped (no --source folder / DRDA_SOURCE_DIR)');
    } else {
      const { rows, skipped } = await storyRows(sourceDir);
      await client.query('begin');
      const district = (await client.query('select id from core.districts where lgd_code = $1 and deleted_at is null', [batch.district_lgd_code])).rows[0];
      if (!district) throw new Error('district not registered');
      let inserted = 0;
      let updated = 0;
      let kept = 0;
      for (const s of rows) {
        const existing = (await client.query(
          'select id, created_by, updated_by, status from content.posts where source_system = $1 and source_record_id = $2', [batch.source_system, s.srid])).rows[0];
        if (!existing) {
          await client.query(
            `insert into content.posts (district_id, kind, title_en, title_te, body_en, body_te, status, consent_recorded_at, trust_level, data_class,
                                        source_system, source_record_id)
             values ($1, 'story', $2, $3, $4, $5, 'draft', null, 'reported', 'restricted', $6, $7)`,
            [district.id, s.title_en, s.title_te, s.body_en, s.body_te, batch.source_system, s.srid]);
          inserted++;
        } else if (existing.created_by === null && existing.updated_by === null && existing.status === 'draft') {
          const u = await client.query(
            'update content.posts set title_en = $2, title_te = $3, body_en = $4, body_te = $5 where id = $1 and (title_en, title_te, body_en, body_te) is distinct from ($2, $3, $4, $5)',
            [existing.id, s.title_en, s.title_te, s.body_en, s.body_te]);
          updated += u.rowCount ?? 0;
        } else {
          kept++;
        }
      }
      await client.query(dryRun ? 'rollback' : 'commit');
      console.log(`stories${dryRun ? ' (dry run, rolled back)' : ''}: ${inserted} inserted as drafts, ${updated} updated, ${kept} kept (changed in the Website Manager since)`);
      for (const s of skipped) console.log(`  not loaded: ${s}`);
    }
  }
} catch (error) {
  try { await client.query('rollback'); } catch { /* not in a transaction */ }
  fail(error instanceof Error ? error.message : String(error));
} finally {
  await client.end().catch(() => {});
}
