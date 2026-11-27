// Generates the field app icons (public/fa-icons) from the portal's brand mark: the green rounded square with "DP"
// (portal.brandMark, DESIGN_DIRECTION tokens). Drawn from simple shapes, no font and no official logo (CLAUDE.md
// principle 7). No dependency: PNG written with node:zlib. Run: node scripts/gen-fieldapp-icons.mjs
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { deflateSync } from 'node:zlib';

const out = join(dirname(fileURLToPath(import.meta.url)), '..', 'public', 'fa-icons');
mkdirSync(out, { recursive: true });

const BG = [0x16, 0xa3, 0x4a]; // --serp-primary-solid (dark theme)
const FG = [0x04, 0x13, 0x0a]; // brand-mark text colour

// Glyph "DP" on a 512 grid.
const rect = (x0, x1, y0, y1) => (x, y) => x >= x0 && x <= x1 && y >= y0 && y <= y1;
const halfRing = (cx, cy, ro, ri) => (x, y) => { const d = Math.hypot(x - cx, y - cy); return x >= cx && d <= ro && d >= ri; };
const GLYPH = [
  rect(120, 160, 160, 352), rect(160, 176, 160, 200), rect(160, 176, 312, 352), halfRing(176, 256, 96, 56),
  rect(292, 332, 160, 352), rect(332, 352, 160, 198), rect(332, 352, 242, 280), halfRing(352, 220, 60, 22),
];
const inGlyph = (x, y) => GLYPH.some((f) => f(x, y));
const inRounded = (x, y, r) => {
  const cx = Math.min(Math.max(x, r), 512 - r);
  const cy = Math.min(Math.max(y, r), 512 - r);
  return Math.hypot(x - cx, y - cy) <= r;
};

function render(size, { maskable }) {
  const ss = 4;
  const px = Buffer.alloc(size * size * 4);
  for (let j = 0; j < size; j += 1) {
    for (let i = 0; i < size; i += 1) {
      let bg = 0; let fg = 0;
      for (let a = 0; a < ss; a += 1) for (let b = 0; b < ss; b += 1) {
        const x = ((i + (a + 0.5) / ss) / size) * 512;
        const y = ((j + (b + 0.5) / ss) / size) * 512;
        const inside = maskable ? true : inRounded(x, y, 96);
        if (!inside) continue;
        bg += 1;
        // Maskable: the glyph shrinks into the 80% safe zone.
        const s = maskable ? 0.72 : 1;
        const gx = 256 + (x - 256) / s; const gy = 256 + (y - 256) / s;
        if (inGlyph(gx, gy)) fg += 1;
      }
      const n = ss * ss; const o = (j * size + i) * 4;
      const t = bg === 0 ? 0 : fg / bg;
      for (let c = 0; c < 3; c += 1) px[o + c] = Math.round(BG[c] * (1 - t) + FG[c] * t);
      px[o + 3] = Math.round((bg / n) * 255);
    }
  }
  return png(size, px);
}

function crc32(buf) {
  let c; const table = crc32.t ??= Array.from({ length: 256 }, (_, n) => { c = n; for (let k = 0; k < 8; k += 1) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
  let crc = 0xffffffff;
  for (const b of buf) crc = table[(crc ^ b) & 0xff] ^ (crc >>> 8);
  return (crc ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type), data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}
function png(size, rgba) {
  const raw = Buffer.alloc((size * 4 + 1) * size);
  for (let y = 0; y < size; y += 1) { raw[y * (size * 4 + 1)] = 0; rgba.copy(raw, y * (size * 4 + 1) + 1, y * size * 4, (y + 1) * size * 4); }
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(size, 0); ihdr.writeUInt32BE(size, 4); ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

writeFileSync(join(out, 'icon-192.png'), render(192, { maskable: false }));
writeFileSync(join(out, 'icon-512.png'), render(512, { maskable: false }));
writeFileSync(join(out, 'icon-maskable-512.png'), render(512, { maskable: true }));
writeFileSync(join(out, 'apple-touch-icon.png'), render(180, { maskable: true }));

const hex = (c) => `#${c.map((v) => v.toString(16).padStart(2, '0')).join('')}`;
const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512"><rect width="512" height="512" rx="96" fill="${hex(BG)}"/>`
  + `<g fill="${hex(FG)}"><path d="M120 160h56a96 96 0 0 1 0 192h-56zm40 40v112h16a56 56 0 0 0 0-112z"/>`
  + `<path d="M292 160h60a60 60 0 0 1 0 120h-20v72h-40zm40 38v44h20a22 22 0 0 0 0-44z"/></g></svg>\n`;
writeFileSync(join(out, 'icon.svg'), svg);
console.log(`wrote icons to ${out}`);
