// Match place names quoted in SERP circulars against the LGD geography for the pilot districts.
// Usage: node match_circular_places.mjs <repo-root>
import fs from 'node:fs';
import path from 'node:path';

const repo = process.argv[2];
const readCsv = (f) => {
  const [h, ...rows] = fs.readFileSync(f, 'utf8').trim().split('\n');
  const cols = h.split(',');
  return rows.map((r) => Object.fromEntries(r.split(',').map((v, i) => [cols[i], v])));
};
const norm = (s) => s.toLowerCase().replace(/[^a-z]/g, '').replace(/(.)\1+/g, '$1');
const lev = (a, b) => {
  const d = Array.from({ length: a.length + 1 }, (_, i) => [i, ...Array(b.length).fill(0)]);
  for (let j = 1; j <= b.length; j++) d[0][j] = j;
  for (let i = 1; i <= a.length; i++) for (let j = 1; j <= b.length; j++)
    d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
  return d[a.length][b.length];
};
const best = (name, list, key) => {
  const n = norm(name);
  let top = null;
  for (const x of list) { const s = lev(n, norm(x[key])); if (!top || s < top.s) top = { s, x }; }
  return top;
};

const out = [];
for (const [code, items] of Object.entries({
  manyam: [
    // Bamboo nursery annexure (SERP/582/2026): [mandal as written, village as written]
    ['Veeragattam', 'S Gopalapuram'], ['Seethampeta', 'Buddaduguda'], ['Bhamini', 'Singidi'],
    ['makkuva', 'Chemudu'], ['Garugubilli', 'Gottivalasa'], ['komarada', 'markondaputti'],
  ],
  vizianagaram: [
    // PAVK list (SERP/680/2025 dt 30-10-2026): mandal as written
    ['Vizianagaram', null], ['Bobbilli', null], ['Ramabhadrapuram', null], ['Cheepurupalli', null], ['Gajapathinagaram', null],
  ],
})) {
  const mandals = readCsv(path.join(repo, 'districts', code, 'geography', 'mandals.csv'));
  const villages = readCsv(path.join(repo, 'districts', code, 'geography', 'villages.csv'));
  for (const [m, v] of items) {
    const bm = best(m, mandals, 'name');
    const row = { district: code, mandal_written: m, mandal_lgd: bm.x.name, mandal_code: bm.x.lgd_code, mandal_edit_distance: bm.s };
    if (v) {
      const inM = villages.filter((x) => x.mandal_lgd_code === bm.x.lgd_code);
      const bv = best(v, inM, 'name');
      Object.assign(row, { village_written: v, village_lgd: bv.x.name, village_code: bv.x.lgd_code, village_edit_distance: bv.s });
    }
    out.push(row);
  }
}
console.table(out);
