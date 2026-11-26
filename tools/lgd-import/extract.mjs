// Extract Andhra Pradesh geography from LGD parquet snapshots into district packs.
// Usage: node extract.mjs <raw-dir> <repo-root>
// Output:
//   <repo>/data/lgd/andhra_pradesh/districts.csv              (all AP districts)
//   <repo>/districts/<code>/geography/mandals.csv             (LGD sub-districts)
//   <repo>/districts/<code>/geography/villages.csv            (LGD villages)
//   <repo>/data/lgd/andhra_pradesh/manifest.json              (provenance, counts, checksums)
import { asyncBufferFromFile, parquetReadObjects, parquetMetadataAsync, parquetSchema } from 'hyparquet';
import { compressors } from 'hyparquet-compressors';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const [rawDir, repo] = process.argv.slice(2);
const AP = '28';
const PILOTS = { vizianagaram: 'Vizianagaram', manyam: 'Parvathipuram Manyam' };

const big = (k, v) => (typeof v === 'bigint' ? Number(v) : v);
const readP = async (name, columns) => {
  const file = await asyncBufferFromFile(path.join(rawDir, name + '.parquet'));
  return parquetReadObjects({ file, compressors, ...(columns ? { columns } : {}) });
};
const csvCell = (v) => {
  const s = v == null ? '' : String(v);
  // escape quotes; neutralise spreadsheet formula injection
  const safe = /^[=+\-@]/.test(s) ? "'" + s : s;
  return /[",\n]/.test(safe) ? '"' + safe.replace(/"/g, '""') + '"' : safe;
};
const writeCsv = (file, header, rows) => {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, [header.join(','), ...rows.map((r) => header.map((h) => csvCell(r[h])).join(','))].join('\n') + '\n', 'utf8');
};
const norm = (s) => String(s || '').toLowerCase().replace(/[^a-z]/g, '');

// Village schema
const vfile = await asyncBufferFromFile(path.join(rawDir, 'villages.parquet'));
const vmeta = await parquetMetadataAsync(vfile);
const vcols = parquetSchema(vmeta).children.map((c) => c.element.name);
console.log('village columns:', vcols.join(', '));

const districts = (await readP('districts')).filter((d) => String(d.state_code) === AP);
const subd = (await readP('subdistricts')).filter((s) => String(s.state_code) === AP);
console.log(`AP districts in LGD: ${districts.length}; AP sub-districts: ${subd.length}`);

writeCsv(path.join(repo, 'data/lgd/andhra_pradesh/districts.csv'),
  ['district_code', 'district_name', 'state_code', 'district_census_2011_code'],
  districts.map((d) => ({ ...d })).sort((a, b) => a.district_name.localeCompare(b.district_name)));

const villagesAll = (await readP('villages')).filter((v) => String(v.state_code) === AP);
console.log(`AP villages in LGD: ${villagesAll.length}`);

const manifest = {
  source: 'Local Government Directory (LGD), Ministry of Panchayati Raj — via the public daily mirror ramseraph.github.io/opendata/lgd',
  official_site: 'https://lgdirectory.gov.in/',
  mirror_metadata: 'https://ramseraph.github.io/opendata/lgd/data/metadata.json',
  extracted_at: new Date().toISOString(),
  state: { code: AP, name: 'Andhra Pradesh' },
  ap_counts: { districts: districts.length, subdistricts: subd.length, villages: villagesAll.length },
  raw_files: {},
  pilots: {},
  note: 'Mirror of the official LGD export. Verify against an official LGD download before production use (OPEN_DECISIONS #5).',
};
for (const f of ['states', 'districts', 'subdistricts', 'villages']) {
  const buf = fs.readFileSync(path.join(rawDir, f + '.parquet'));
  manifest.raw_files[f] = { sha256: crypto.createHash('sha256').update(buf).digest('hex'), bytes: buf.length };
}
const dl = JSON.parse(fs.readFileSync(path.join(rawDir, 'download_list.json'), 'utf8'));
for (const [k, url, sha, , rows, observed] of dl) Object.assign(manifest.raw_files[k], { url, expected_sha256: sha, rows, observed_on: observed });

for (const [code, name] of Object.entries(PILOTS)) {
  const d = districts.find((x) => norm(x.district_name) === norm(name));
  if (!d) { console.log(`!! ${name} not found. Candidates:`, districts.map((x) => x.district_name).join(' | ')); continue; }
  const mandals = subd.filter((s) => String(s.district_code) === String(d.district_code))
    .map((s) => ({ lgd_code: s.subdistrict_code, name: s.subdistrict_name, district_lgd_code: d.district_code, census_2011_code: s.subdistrict_census_2011_code, lgd_version: s.subdistrict_version }))
    .sort((a, b) => a.name.localeCompare(b.name));
  const mset = new Set(mandals.map((m) => String(m.lgd_code)));
  const vill = villagesAll.filter((v) => String(v.district_code) === String(d.district_code));
  const sample = vill[0] || {};
  const vcode = 'village_code' in sample ? 'village_code' : vcols.find((c) => /village.*code/.test(c));
  const vname = 'village_name' in sample ? 'village_name' : vcols.find((c) => /village.*name/.test(c) && !/local/.test(c));
  const vlocal = vcols.find((c) => /village.*name.*local|local.*name/.test(c));
  const vsub = 'subdistrict_code' in sample ? 'subdistrict_code' : vcols.find((c) => /subdistrict.*code/.test(c));
  const vstatus = vcols.find((c) => /status|category|type/.test(c));
  const villages = vill.map((v) => ({
    lgd_code: v[vcode], name: v[vname], name_local: vlocal ? v[vlocal] : '', mandal_lgd_code: v[vsub],
    census_2011_code: v.village_census_2011_code ?? '', status: vstatus ? v[vstatus] : '',
  })).sort((a, b) => String(a.mandal_lgd_code).localeCompare(String(b.mandal_lgd_code)) || String(a.name).localeCompare(String(b.name)));
  const orphan = villages.filter((v) => !mset.has(String(v.mandal_lgd_code))).length;

  const base = path.join(repo, 'districts', code, 'geography');
  writeCsv(path.join(base, 'mandals.csv'), ['lgd_code', 'name', 'district_lgd_code', 'census_2011_code', 'lgd_version'], mandals);
  writeCsv(path.join(base, 'villages.csv'), ['lgd_code', 'name', 'name_local', 'mandal_lgd_code', 'census_2011_code', 'status'], villages);
  const perMandal = Object.fromEntries(mandals.map((m) => [m.name, villages.filter((v) => String(v.mandal_lgd_code) === String(m.lgd_code)).length]));
  manifest.pilots[code] = { district_name: d.district_name, district_lgd_code: d.district_code, mandals: mandals.length, villages: villages.length, villages_without_mandal: orphan, villages_per_mandal: perMandal, village_columns_used: { vcode, vname, vlocal, vsub, vstatus } };
  console.log(`\n${d.district_name} (LGD ${d.district_code}): ${mandals.length} mandals, ${villages.length} villages, ${orphan} without mandal`);
  console.log('  ' + mandals.map((m) => `${m.name} (${perMandal[m.name]})`).join(', '));
}
fs.writeFileSync(path.join(repo, 'data/lgd/andhra_pradesh/manifest.json'), JSON.stringify(manifest, big, 2));
console.log('\nAP districts:', districts.map((x) => x.district_name).sort().join(' | '));
