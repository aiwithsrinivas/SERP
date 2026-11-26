// Builds the static illustration files of the public site from the approved design's illustration kit (art/pdart.mjs).
//   node scripts/build-art.mjs           write public/art/*.svg, src/art/icons.generated.ts, src/art/journey.generated.ts
//   node scripts/build-art.mjs --check   fail when a committed file differs from what the kit produces (CI / Vitest)
// The drawings become cacheable <img> files: no inline SVG markup in pages, no dangerouslySetInnerHTML and no client
// JavaScript (DESIGN_DIRECTION §4.5 "Illustration kit"; performance budget PUBLIC_WEBSITE_SITEMAP §5).
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import PDART from '../art/pdart.mjs';

const app = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const outArt = join(app, 'public', 'art');
const outSrc = join(app, 'src', 'art');
const check = process.argv.includes('--check');
const NS = 'xmlns="http://www.w3.org/2000/svg"';

/** Keeps only the <defs> children whose id the drawing references (url(#id) or href="#id"), transitively. */
function pruneDefs(defsXml, body) {
  // Split the defs into top-level elements with a depth counter (the kit emits well-formed XML without comments).
  const items = [];
  let depth = 0;
  let start = -1;
  for (const m of defsXml.matchAll(/<(\/?)([a-zA-Z][\w:-]*)\b[^>]*?(\/?)>/g)) {
    const closing = m[1] === '/';
    const selfClosing = m[3] === '/';
    if (!closing && depth === 0) start = m.index;
    if (!closing && !selfClosing) depth += 1;
    if (closing) depth -= 1;
    if (depth === 0 && start >= 0) {
      const xml = defsXml.slice(start, m.index + m[0].length);
      const id = /^<[^>]*\bid="([^"]+)"/.exec(xml)?.[1];
      if (id) items.push({ id, xml });
      start = -1;
    }
  }
  const refs = (xml) => new Set([...xml.matchAll(/url\(#([^)]+)\)|href="#([^"]+)"/g)].map((m) => m[1] ?? m[2]));
  const keep = new Set();
  const queue = [...refs(body)];
  while (queue.length > 0) {
    const id = queue.pop();
    if (keep.has(id)) continue;
    const item = items.find((i) => i.id === id);
    if (!item) continue;
    keep.add(id);
    queue.push(...refs(item.xml));
  }
  return items.filter((i) => keep.has(i.id)).map((i) => i.xml).join('');
}

// Default appearance the prototype gave the terraces through page CSS (pd.css .jr-stone-t / .jr-stone-s / .jr-glow);
// inside a standalone file it must travel with the drawing.
const TERRACE_STYLE = '<style>.jr-stone-t{fill:#FFF9EA;stroke:#FFF9EA}.jr-stone-s{fill:#E3D3B3;stroke:#E3D3B3}.jr-glow{stroke:#fff;stroke-width:0;opacity:.95}</style>';

function file(viewBox, body, extraDefs = '', attrs = '') {
  const all = PDART.GRADIENTS + PDART.terraceDefs().replace(/^<defs>|<\/defs>$/g, '') + Object.values(PDART.TOPO).join('') +
    PDART.SLIDE_DEFS.replace(/^<defs>|<\/defs>$/g, '') + PDART.vignetteSymbols().replace(/^<defs>|<\/defs>$/g, '') + extraDefs;
  const defs = pruneDefs(all, body);
  const style = /jr-stone|jr-glow/.test(body + defs) ? TERRACE_STYLE : '';
  return `<svg ${NS} viewBox="${viewBox}"${attrs}>${style}${defs ? `<defs>${defs}</defs>` : ''}${body}</svg>\n`;
}

/** Strips the outer <svg ...> of a kit drawing and returns [viewBox, inner]. */
function unwrap(svg) {
  const m = /^<svg\b([^>]*)>([\s\S]*)<\/svg>$/.exec(svg.trim());
  if (!m) throw new Error('not an svg');
  const vb = /viewBox="([^"]+)"/.exec(m[1])?.[1];
  const par = /preserveAspectRatio="([^"]+)"/.exec(m[1])?.[1];
  return [vb, m[2], par ? ` preserveAspectRatio="${par}"` : ''];
}

const outputs = new Map();
const put = (name, content) => outputs.set(name, content);

// Scheme / audience scenes ("stops" 1-10) as used by <use href="#stN" width="240" height="280"> in the prototype.
for (let n = 1; n <= 10; n += 1) {
  const sym = PDART.stopSymbols(new Set([`st${n}`]));
  put(`art/st${n}.svg`, file('0 0 240 280', `${sym}<use href="#st${n}" width="240" height="280"/>`));
}
// Livelihood vignettes (FPO, CHC, IFC).
for (const k of ['fpo', 'chc', 'ifc']) {
  const [vb, inner] = unwrap(PDART.vignette(k));
  put(`art/vg-${k}.svg`, file(vb, inner));
}
// Drawn slide scenes ("Approved photo goes here") and portrait placeholders.
for (const [i, kind] of ['dawn', 'market', 'river', 'dusk', 'millet'].entries()) {
  const [vb, inner, par] = unwrap(PDART.slideArt(kind, i + 1, 'h'));
  put(`art/slide-${kind}.svg`, file(vb, inner, '', par));
}
for (let n = 1; n <= 5; n += 1) {
  const [vb, inner, par] = unwrap(PDART.portrait(n, n - 1));
  put(`art/portrait-${n}.svg`, file(vb, inner, '', par));
}
// Hill-contour pattern, light (dark bands) and dark (light pages) variants.
for (const [name, color, opacity] of [['light', '#FFFFFF', 0.07], ['dark', '#0F2A21', 0.05]]) {
  const [vb, inner, par] = unwrap(PDART.hillPattern({ color, opacity }));
  put(`art/hills-${name}.svg`, file(vb, `<g style="color:${color}">${inner}</g>`, '', par));
}
// The six-terrace journey: scene, the walking "You" figure, and the phone minis.
const scene = PDART.terraceScene();
const TZ = PDART.TZ;
put('art/terraces.svg', file(`0 0 ${TZ.w} ${TZ.h}`, scene.svg, '', ' preserveAspectRatio="xMidYMid meet"'));
{
  const [vb, inner] = unwrap(PDART.youSvg());
  put('art/you.svg', file(vb, inner));
}
const sprite = PDART.terraceSprite().replace(/^<defs>|<\/defs>$/g, '');
for (let k = 1; k <= 6; k += 1) {
  const [vb, inner] = unwrap(PDART.terraceMini(k));
  put(`art/terrace-mini-${k}.svg`, file(vb, inner.replace(/<g class="jr-you-mini">[\s\S]*<\/g>$/, ''), sprite));
}

// Journey geometry (percentages of the scene), used to position the step buttons and the "You" figure.
const pct = (v, of) => `${+((v / of) * 100).toFixed(3)}%`;
const journey = {
  aspect: `${TZ.w}/${TZ.h}`,
  youWidth: pct(scene.youW, TZ.w),
  stops: scene.stops.map((b) => ({ l: pct(b.l, TZ.w), t: pct(b.t, TZ.h), w: pct(b.w, TZ.w), h: pct(b.h, TZ.h) })),
  you: scene.you.map(([x, y]) => ({ x: pct(x, TZ.w), y: pct(y, TZ.h) })),
};
put('src/journey.generated.ts', `// GENERATED by scripts/build-art.mjs from art/pdart.mjs (the approved design's terraces scene). Do not edit.\nexport const journeyGeometry = ${JSON.stringify(journey, null, 2)} as const;\n`);

// Icons: the kit's outline icon set as plain data (tag + attributes), rendered by <Icon> as React elements.
const camel = (a) => a.replace(/-([a-z])/g, (_, c) => c.toUpperCase());
const icons = {};
for (const [name, body] of Object.entries(PDART.ICONS)) {
  const els = [];
  for (const m of body.matchAll(/<(path|circle|rect|ellipse|polyline|polygon|line)\b([^>]*?)\/?>/g)) {
    const attrs = {};
    for (const a of m[2].matchAll(/([a-zA-Z-]+)="([^"]*)"/g)) attrs[camel(a[1])] = a[2];
    els.push([m[1], attrs]);
  }
  if (els.length === 0) throw new Error(`icon ${name}: no elements`);
  icons[name] = els;
}
put('src/icons.generated.ts', `// GENERATED by scripts/build-art.mjs from art/pdart.mjs (the approved design's outline icon set). Do not edit.\n` +
  `export const iconData = ${JSON.stringify(icons)} as const satisfies Record<string, readonly (readonly [string, Record<string, string>])[]>;\n` +
  `export type IconName = keyof typeof iconData;\n`);

const target = (name) => (name.startsWith('art/') ? join(outArt, name.slice(4)) : join(outSrc, name.slice(4)));
let drift = 0;
let bytes = 0;
for (const [name, content] of outputs) {
  const path = target(name);
  bytes += Buffer.byteLength(content);
  if (check) {
    if (!existsSync(path) || readFileSync(path, 'utf8') !== content) { console.error(`drift: ${name}`); drift += 1; }
  } else {
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, content);
  }
}
if (check) {
  const known = new Set([...outputs.keys()].filter((n) => n.startsWith('art/')).map((n) => n.slice(4)));
  for (const f of existsSync(outArt) ? readdirSync(outArt) : []) if (!known.has(f)) { console.error(`stale: public/art/${f}`); drift += 1; }
  if (drift > 0) { console.error(`build-art: ${drift} file(s) out of date; run pnpm --filter @serp/public-web art`); process.exit(1); }
  console.log(`build-art: ${outputs.size} files up to date`);
} else {
  console.log(`build-art: wrote ${outputs.size} files (${Math.round(bytes / 1024)} KiB)`);
}
