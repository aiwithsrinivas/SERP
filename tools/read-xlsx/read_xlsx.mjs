// Minimal, dependency-free reader for an already-unzipped .xlsx folder.
// Prints every sheet as rows (shared strings, inline strings, numbers, formulas' cached values).
// Usage: node read_xlsx.mjs <unzipped-dir>
import fs from 'node:fs';
import path from 'node:path';

const dir = process.argv[2];
const rd = (p) => fs.readFileSync(path.join(dir, p), 'utf8');
const dec = (s) => s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, '&');

let shared = [];
if (fs.existsSync(path.join(dir, 'xl/sharedStrings.xml'))) {
  const xml = rd('xl/sharedStrings.xml');
  shared = [...xml.matchAll(/<si>([\s\S]*?)<\/si>/g)].map((m) => [...m[1].matchAll(/<t[^>]*>([\s\S]*?)<\/t>/g)].map((t) => dec(t[1])).join(''));
}
const wb = rd('xl/workbook.xml');
const rels = rd('xl/_rels/workbook.xml.rels');
const sheets = [...wb.matchAll(/<sheet [^>]*name="([^"]+)"[^>]*r:id="([^"]+)"/g)].map((m) => {
  const target = rels.match(new RegExp(`Id="${m[2]}"[^>]*Target="([^"]+)"`))?.[1] || rels.match(new RegExp(`Target="([^"]+)"[^>]*Id="${m[2]}"`))?.[1];
  return { name: dec(m[1]), file: 'xl/' + target.replace(/^\/?xl\//, '') };
});
const colIdx = (ref) => ref.replace(/\d+/g, '').split('').reduce((n, c) => n * 26 + (c.charCodeAt(0) - 64), 0) - 1;

for (const s of sheets) {
  const xml = rd(s.file);
  const merges = [...xml.matchAll(/<mergeCell ref="([^"]+)"/g)].map((m) => m[1]);
  console.log(`\n=== Sheet: ${s.name}${merges.length ? `  (merged: ${merges.join(' ')})` : ''}`);
  for (const r of xml.matchAll(/<row [^>]*r="(\d+)"[^>]*>([\s\S]*?)<\/row>/g)) {
    const cells = [];
    for (const c of r[2].matchAll(/<c r="([A-Z]+\d+)"([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g)) {
      const t = (c[2].match(/t="([^"]+)"/) || [])[1];
      const inner = c[3] || '';
      const v = (inner.match(/<v>([\s\S]*?)<\/v>/) || [])[1];
      const f = (inner.match(/<f[^>]*>([\s\S]*?)<\/f>/) || [])[1];
      let val = '';
      if (t === 's') val = shared[+v] ?? '';
      else if (t === 'inlineStr') val = [...inner.matchAll(/<t[^>]*>([\s\S]*?)<\/t>/g)].map((x) => dec(x[1])).join('');
      else if (v != null) val = dec(v);
      if (val !== '' || f) cells[colIdx(c[1])] = f ? `${val} {=${dec(f)}}` : val;
    }
    if (cells.length) console.log(`R${r[1]}: ` + Array.from(cells, (x) => (x == null ? '' : String(x).replace(/\s+/g, ' ').trim())).join(' | '));
  }
}
