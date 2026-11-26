// Illustration kit of the APPROVED public-site design (DESIGN_DIRECTION §4.5), ported verbatim from the clickable
// prototype (prototype/index.html, `const PDART`). The prototype itself is never edited; changes to the drawings are
// made here. It only builds SVG strings: scripts/build-art.mjs turns them into static files in public/art and the
// icon table in src/art/icons.generated.ts. Nothing here runs in the browser or at request time.
/* eslint-disable */
const PDART=(()=>{const M={};
M.icons=(()=>{
const P = {
search: '<circle cx="11" cy="11" r="6.5"/><path d="m20 20-4.2-4.2"/>',
phone: '<path d="M5.5 3.5h3l1.6 4-2 1.3a11 11 0 0 0 5.1 5.1l1.3-2 4 1.6v3A2 2 0 0 1 16.4 18.5 13.5 13.5 0 0 1 3.5 5.6a2 2 0 0 1 2-2.1Z"/>',
chevDown: '<path d="m6 9 6 6 6-6"/>',
chevRight: '<path d="m9 6 6 6-6 6"/>',
chevLeft: '<path d="m15 6-6 6 6 6"/>',
arrowRight: '<path d="M4.5 12h15M13.5 6l6 6-6 6"/>',
arrowLeft: '<path d="M19.5 12h-15M10.5 6l-6 6 6 6"/>',
arrowDown: '<path d="M12 4.5v15M6 13.5l6 6 6-6"/>',
external: '<path d="M14 4h6v6M20 4l-9 9M18 14v4a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h4"/>',
play: '<path d="M8 5.5v13l10.5-6.5Z" fill="currentColor"/>',
pause: '<path d="M8.5 5.5v13M15.5 5.5v13" stroke-width="2.6"/>',
file: '<path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8Z"/><path d="M14 3v5h5M9 13h6M9 17h4"/>',
calendar: '<rect x="3.5" y="5" width="17" height="15.5" rx="2.5"/><path d="M3.5 10h17M8 3v4M16 3v4"/>',
clock: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
users: '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c0-3.6 2.9-6.5 6.5-6.5s6.5 2.9 6.5 6.5"/><path d="M16 4.6a3.5 3.5 0 0 1 0 6.8M18.5 14c1.9.9 3 3 3 6"/>',
savings: '<path d="M4 11.5C4 8 7.6 5.5 12 5.5c1.3 0 2.5.2 3.6.6L19 4.5v3.6c1 1 1.5 2.1 1.5 3.4 0 .9-.2 1.7-.7 2.5l.7 1v2h-2.2c-.8.6-1.8 1-2.8 1.3V20h-3v-1.5h-3V20H6.5v-2.2A6 6 0 0 1 4 11.5Z"/><circle cx="16" cy="10.5" r=".6" fill="currentColor"/><path d="M9 9h4"/>',
store: '<path d="M4 9.5 5.5 4h13L20 9.5"/><path d="M4 9.5a2.7 2.7 0 0 0 5.3 0 2.7 2.7 0 0 0 5.4 0 2.7 2.7 0 0 0 5.3 0"/><path d="M5.5 12.5V20h13v-7.5M10 20v-4.5h4V20"/>',
tractor: '<circle cx="7.5" cy="15.8" r="3.7"/><circle cx="18" cy="17.3" r="2.2"/><path d="M11.2 15.8h4.6M4.5 12.3V7.5h5.8l2 5H18a2 2 0 0 1 2 2v.7M10 7.5V4.5M14.5 12.5v-3"/>', // Design 2 (CHC)
cap: '<path d="M2.5 9 12 4.5 21.5 9 12 13.5Z"/><path d="M6.5 11v4.5c0 1.4 2.5 3 5.5 3s5.5-1.6 5.5-3V11M21.5 9v5"/>',
bank: '<path d="M3.5 9.5 12 4l8.5 5.5Z"/><path d="M5.5 9.5v8M10 9.5v8M14 9.5v8M18.5 9.5v8M3 20.5h18"/>',
briefcase: '<rect x="3.5" y="7" width="17" height="12.5" rx="2.5"/><path d="M9 7V5.5A1.5 1.5 0 0 1 10.5 4h3A1.5 1.5 0 0 1 15 5.5V7M3.5 12.5h17"/>',
check: '<path d="m5 12.5 4.5 4.5L19 7.5"/>',
checkCircle: '<circle cx="12" cy="12" r="8.5"/><path d="m8.5 12.2 2.4 2.4 4.8-5"/>',
info: '<circle cx="12" cy="12" r="8.5"/><path d="M12 11v5.5M12 7.8v.2"/>',
pin: '<path d="M12 21s-6.5-5.6-6.5-11a6.5 6.5 0 0 1 13 0c0 5.4-6.5 11-6.5 11Z"/><circle cx="12" cy="10" r="2.4"/>',
mail: '<rect x="3" y="5.5" width="18" height="13" rx="2.5"/><path d="m4 7.5 8 6 8-6"/>',
building: '<path d="M4.5 20.5V5.5a1.5 1.5 0 0 1 1.5-1.5h7a1.5 1.5 0 0 1 1.5 1.5v15M14.5 9.5h4a1.5 1.5 0 0 1 1.5 1.5v9.5M3 20.5h18M8 8h3M8 11.5h3M8 15h3"/>',
image: '<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><circle cx="9" cy="9.5" r="1.8"/><path d="m4 17 4.5-4.5 3.5 3.5 2.5-2.5L20 18.5"/>',
video: '<rect x="3" y="6" width="13" height="12" rx="2.5"/><path d="m16 10.5 5-3v9l-5-3"/>',
news: '<path d="M5 4.5h11.5a1.5 1.5 0 0 1 1.5 1.5v12.5a2 2 0 0 0 2 2H6a2 2 0 0 1-2-2V5.5a1 1 0 0 1 1-1Z"/><path d="M18 9.5h2v9a2 2 0 0 1-2 2M8 8.5h6M8 12h6M8 15.5h4"/>',
book: '<path d="M12 6.5C10 5 7.5 4.5 4 4.5v13c3.5 0 6 .5 8 2 2-1.5 4.5-2 8-2v-13c-3.5 0-6 .5-8 2Z"/><path d="M12 6.5v13"/>',
package: '<path d="M12 3.5 20 8v8l-8 4.5L4 16V8Z"/><path d="m4 8 8 4.5L20 8M12 12.5v8M8 5.8l8 4.4"/>',
quote: '<path d="M5 18.5c3-1 4.5-3.5 4.5-7V6.5H4.5v5h5M14.5 18.5c3-1 4.5-3.5 4.5-7V6.5h-5v5h5"/>',
megaphone: '<path d="M4 10v4a1 1 0 0 0 1 1h2l8 4.5v-15L7 9H5a1 1 0 0 0-1 1Z"/><path d="M7.5 15l1.2 4.5h2.3l-1-4M18 9.5a3.5 3.5 0 0 1 0 5"/>',
tender: '<rect x="5" y="4" width="14" height="17" rx="2"/><path d="M9 4V3h6v1M8.5 9.5h7M8.5 13h7M8.5 16.5h4"/>',
globe: '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c2.3 2.4 3.5 5.2 3.5 8.5s-1.2 6.1-3.5 8.5c-2.3-2.4-3.5-5.2-3.5-8.5S9.7 5.9 12 3.5Z"/>',
shield: '<path d="M12 3.5 19 6v5.5c0 4.4-2.9 7.8-7 9-4.1-1.2-7-4.6-7-9V6Z"/><path d="m9 12 2 2 4-4"/>',
access: '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="7.6" r="1.3" fill="currentColor" stroke="none"/><path d="M7.5 10.2 12 11l4.5-.8M12 11v3.2l-2.2 3.6M12 14.2l2.2 3.6"/>',
sitemap: '<rect x="9" y="3.5" width="6" height="5" rx="1.2"/><rect x="3" y="15.5" width="6" height="5" rx="1.2"/><rect x="15" y="15.5" width="6" height="5" rx="1.2"/><path d="M12 8.5v3.5M6 15.5V12h12v3.5"/>',
x: '<path d="M6 6l12 12M18 6 6 18"/>',
menu: '<path d="M4 7h16M4 12h16M4 17h16"/>',
filter: '<path d="M4 5.5h16l-6.2 7.3v5.5l-3.6 1.7v-7.2Z"/>',
download: '<path d="M12 4v11M7 10.5l5 5 5-5M5 19.5h14"/>',
sprout: '<path d="M12 20.5V11M12 11c0-3.6-2.4-6-6.5-6 0 3.6 2.4 6 6.5 6ZM12 13.5c0-3.2 2.2-5.5 6.5-5.5 0 3.2-2.2 5.5-6.5 5.5Z"/>',
wheat: '<path d="M12 21V9.5M12 9.5c-1.8-.7-2.6-2.3-2.5-4.5 1.8.4 2.6 1.9 2.5 4.5Zm0 0c1.8-.7 2.6-2.3 2.5-4.5-1.8.4-2.6 1.9-2.5 4.5ZM12 14c-2-.4-3.2-1.8-3.4-4 2 .2 3.2 1.6 3.4 4Zm0 0c2-.4 3.2-1.8 3.4-4-2 .2-3.2 1.6-3.4 4ZM12 18.3c-2-.4-3.2-1.8-3.4-4 2 .2 3.2 1.6 3.4 4Zm0 0c2-.4 3.2-1.8 3.4-4-2 .2-3.2 1.6-3.4 4Z"/>',
headset: '<path d="M4.5 13.5V12a7.5 7.5 0 0 1 15 0v1.5"/><rect x="3.5" y="13" width="4" height="6" rx="1.5"/><rect x="16.5" y="13" width="4" height="6" rx="1.5"/><path d="M18.5 19c0 1.2-1.6 2-4 2h-1.5"/>',
signpost: '<path d="M12 3v18M12 5.5h6.5L21 8l-2.5 2.5H12M12 12.5H5.5L3 15l2.5 2.5H12"/>',
handHeart: '<path d="M3 14.5 6 13l4.5 1.5h3a1.5 1.5 0 0 1 0 3H10M14.5 17.5l4.6-1.9a1.5 1.5 0 0 1 1.4 2.6L14 21.5H7.5L3 19.5"/><path d="M15.5 10.8 12.6 8a1.9 1.9 0 0 1 2.9-2.4 1.9 1.9 0 0 1 2.9 2.4Z"/>',
layers: '<path d="m12 3.5 8.5 4.5-8.5 4.5L3.5 8Z"/><path d="m3.5 12 8.5 4.5 8.5-4.5M3.5 16l8.5 4.5 8.5-4.5"/>',
leaf: '<path d="M5 19c0-8 5-13.5 15-14 .2 9.7-5.5 15-13 15"/><path d="M5 19c3-4 6-6.5 10-8.5"/>',
cow: '<path d="M6 8.5h10.5a3 3 0 0 1 3 3V15h-2v4.5h-2V15H9v4.5H7V15a3.5 3.5 0 0 1-3.5-3.5V10"/><path d="M3.5 10 2 7.5M6 8.5 5 5.5M16 8.5l1-3"/>',
sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M4.6 4.6 6 6M18 18l1.4 1.4M2.5 12h2M19.5 12h2M4.6 19.4 6 18M18 6l1.4-1.4"/>',
spark: '<path d="M12 3.5c.6 4.3 2.2 6.5 6.5 8.5-4.3 2-5.9 4.2-6.5 8.5-.6-4.3-2.2-6.5-6.5-8.5 4.3-2 5.9-4.2 6.5-8.5Z"/>',
home: '<path d="M4 10.5 12 4l8 6.5V19a1.5 1.5 0 0 1-1.5 1.5H15v-6H9v6H5.5A1.5 1.5 0 0 1 4 19Z"/>',
list: '<path d="M9 6.5h11M9 12h11M9 17.5h11M4.5 6.5h.01M4.5 12h.01M4.5 17.5h.01" stroke-width="2"/>',
grid: '<rect x="4" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.5"/>',
archive: '<rect x="3.5" y="4.5" width="17" height="4.5" rx="1.2"/><path d="M5 9v9.5A1.5 1.5 0 0 0 6.5 20h11a1.5 1.5 0 0 0 1.5-1.5V9M10 13h4"/>',
lock: '<rect x="5" y="10.5" width="14" height="10" rx="2.5"/><path d="M8 10.5V8a4 4 0 0 1 8 0v2.5"/>',
hand: '<path d="M8 13V6.5a1.5 1.5 0 0 1 3 0V12M11 11.5V5a1.5 1.5 0 0 1 3 0v6.5M14 11.5V6.5a1.5 1.5 0 0 1 3 0V14c0 3.9-2.6 6.5-6 6.5-2.4 0-3.7-1-5.2-3.2L4 14.6a1.5 1.5 0 0 1 2.4-1.8L8 15"/>',
question: '<circle cx="12" cy="12" r="8.5"/><path d="M9.6 9.4a2.5 2.5 0 0 1 4.8 1c0 1.7-2.4 2.2-2.4 3.6M12 17.2v.1"/>',
rupeeOff: '<path d="M7 5h10M7 9h10M10 5c3 0 4.5 1.6 4.5 4S13 13 10 13H8l6.5 6.5"/>',
map: '<path d="M9 4.5 3.5 6.5v13l5.5-2 6 2 5.5-2v-13l-5.5 2-6-2Z"/><path d="M9 4.5v13M15 6.5v13"/>',
camera: '<path d="M4 8.5A1.5 1.5 0 0 1 5.5 7h2.2l1.5-2h5.6l1.5 2h2.2A1.5 1.5 0 0 1 20 8.5v9a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 17.5Z"/><circle cx="12" cy="12.8" r="3.3"/>',
route: '<circle cx="6" cy="18" r="2.3"/><circle cx="18" cy="6" r="2.3"/><path d="M8.3 18H15a3 3 0 0 0 0-6H9a3 3 0 0 1 0-6h6.7"/>',
warehouse: '<path d="M3.5 20V9.5L12 4.5l8.5 5V20M7.5 20v-7h9v7M7.5 16.5h9"/>',
cluster: '<rect x="4" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.5"/>',
rupee: '<path d="M7.5 5.5h9M7.5 9.5h9M7.5 5.5c6 0 6 8 0 8l6.5 6"/>',
millet: '<path d="M12 21V8.5M12 8.5c-1.6-1.2-2-3-1.5-5 1.7.7 2.4 2.6 1.5 5Zm0 0c1.6-1.2 2-3 1.5-5M12 12.5c-2.2-.3-3.7-1.8-4-4M12 12.5c2.2-.3 3.7-1.8 4-4M12 16.5c-2.2-.3-3.7-1.8-4-4M12 16.5c2.2-.3 3.7-1.8 4-4"/>',
family: '<circle cx="8" cy="7.5" r="2.6"/><circle cx="16.5" cy="9" r="2"/><path d="M3.5 19.5c0-3.1 2-5.6 4.5-5.6s4.5 2.5 4.5 5.6M13.5 19.5c0-2.5 1.3-4.5 3-4.5s3 2 3 4.5"/>',
basket: '<path d="M4 10h16l-1.5 9.5h-13L4 10ZM8.5 10 11 4.5M15.5 10 13 4.5M9.5 13.5v3M14.5 13.5v3"/>',
};
function icon(name, size = 20, extra = '') {
const body = P[name];
if (!body) throw new Error('icon ' + name);
let cls = 'ic';
const m = extra.match(/class="([^"]*)"/);
if (m) { cls = m[1].split(/\s+/).includes('ic') ? m[1] : 'ic ' + m[1]; extra = extra.replace(m[0], '').trim(); }
return `<svg class="${cls}" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false"${extra ? ' ' + extra : ''}>${body}</svg>`;
}
const ICONS = P;
return {icon,ICONS};})();
M.core=(()=>{
const f = (n) => String(Math.round(n * 10) / 10);
const E = [0.894, 0.447];   // +a axis (right-down)
const D = [-0.894, 0.447];  // +b axis (left-down)
const P = (o, a, b, c = 0) => [o[0] + a * E[0] + b * D[0], o[1] + a * E[1] + b * D[1] - c];
const pts = (arr) => arr.map((p) => f(p[0]) + ',' + f(p[1])).join(' ');
const poly = (arr, fill, extra = '') =>
`<polygon points="${pts(arr)}" fill="${fill}" stroke="${fill}" stroke-width="1.4" stroke-linejoin="round"${extra ? ' ' + extra : ''}/>`;
const flat = (arr, fill, extra = '') => `<polygon points="${pts(arr)}" fill="${fill}"${extra ? ' ' + extra : ''}/>`;
function rng(seed) {
let a = seed >>> 0;
return () => { a |= 0; a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
const origin = (c, w, d) => [c[0] - (w / 2) * E[0] - (d / 2) * D[0], c[1] - (w / 2) * E[1] - (d / 2) * D[1]];
const pointer = (c, w, d, z = 0) => { const o = origin(c, w, d); return (a, b, k = 0) => P(o, a, b, z + k); };
function box(c, w, d, h, fills, z = 0) {
const p = pointer(c, w, d, z);
const B1 = p(w, 0), B2 = p(w, d), B3 = p(0, d), T0 = p(0, 0, h), T1 = p(w, 0, h), T2 = p(w, d, h), T3 = p(0, d, h);
let s = '';
if (fills.left) s += poly([B3, B2, T2, T3], fills.left);
if (fills.right) s += poly([B2, B1, T1, T2], fills.right);
if (fills.top) s += poly([T0, T1, T2, T3], fills.top);
return s;
}
function cyl(c, rx, h, fills, z = 0, ry = rx / 2) {
const cx = c[0], cy = c[1] - z;
return `<path d="M${f(cx - rx)},${f(cy)}L${f(cx - rx)},${f(cy - h)}L${f(cx + rx)},${f(cy - h)}L${f(cx + rx)},${f(cy)}A${f(rx)},${f(ry)} 0 0 1 ${f(cx - rx)},${f(cy)}Z" fill="${fills.side}"/>` +
`<ellipse cx="${f(cx)}" cy="${f(cy - h)}" rx="${f(rx)}" ry="${f(ry)}" fill="${fills.top}"/>`;
}
const shadow = (cx, cy, rx, ry, op = 1) => `<ellipse cx="${f(cx)}" cy="${f(cy)}" rx="${f(rx)}" ry="${f(ry)}" fill="url(#gShadow)"${op !== 1 ? ` opacity="${op}"` : ''}/>`;
function island(rx = 84, h = 20, opts = {}) {
const ry = rx / 2, lip = 7, deep = opts.deep ?? 13;
const r = rng(opts.seed || 7);
let tufts = '';
for (let i = 0; i < 10; i++) {
const t = Math.PI * (0.1 + 0.8 * (i / 9));
const x = Math.cos(t) * rx * 0.96, y = Math.sin(t) * ry * 0.96;
const c = ['#FFD27A', '#FFFFFF', '#F6A7A0', '#FFFFFF'][Math.floor(r() * 4)];
if (r() > 0.4) tufts += `<circle cx="${f(-x)}" cy="${f(y + lip + 3 + r() * 4)}" r="${f(1.5 + r() * 1.2)}" fill="${c}" opacity=".9"/>`;
}
const by = h + ry + deep;
return shadow(10, by + 30, rx + 10, ry * 0.42 + 6, 0.75) +
`<path d="M${-rx},0 L${-rx},${h} A${rx},${ry + deep} 0 0 0 ${rx},${h} L${rx},0 Z" fill="url(#gSoil)"/>` +
`<path d="M${-rx * 0.86},${h + ry * 0.62} A${rx},${ry + deep} 0 0 0 ${rx * 0.86},${h + ry * 0.62} A${rx * 0.9},${ry + deep * 0.4} 0 0 1 ${-rx * 0.86},${h + ry * 0.62} Z" fill="#6E3B21" opacity=".32"/>` +
`<path d="M${-rx + 3},${h * 0.5 + 8} A${rx - 3},${ry} 0 0 0 ${rx - 3},${h * 0.5 + 8}" fill="none" stroke="#F4C796" stroke-width="2" opacity=".4"/>` +
`<path d="M${-rx + 8},${h + 14} A${rx - 8},${ry} 0 0 0 ${rx - 8},${h + 14}" fill="none" stroke="#F4C796" stroke-width="1.6" stroke-dasharray="10 7" opacity=".3"/>` +
`<path d="M${-rx},0 L${-rx},${lip} A${rx},${ry} 0 0 0 ${rx},${lip} L${rx},0 Z" fill="url(#gGrassLip)"/>` +
`<ellipse cx="0" cy="0" rx="${rx}" ry="${ry}" fill="url(#gGrass)"/>` +
`<path d="M${-rx + 3},-2 A${rx - 3},${ry - 2} 0 0 1 ${rx - 3},-2" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" opacity=".55"/>` +
tufts;
}
function treeRound(x, y, s = 1, canopy = 'url(#gCanopy)') {
return `<g transform="translate(${f(x)},${f(y)}) scale(${s})">` + shadow(4, 1, 20, 6.5) +
`<path d="M-3.2,0 C-2.6,-8 -2.6,-14 -2.2,-20 L2.2,-20 C2.6,-14 2.6,-8 3.2,0 Z" fill="url(#gTrunk)"/>` +
`<circle cx="0" cy="-36" r="20" fill="${canopy}"/>` +
`<circle cx="-10" cy="-27" r="11" fill="${canopy}"/>` +
`<circle cx="11" cy="-28" r="10" fill="${canopy}" />` +
`<ellipse cx="-7" cy="-45" rx="7" ry="5" fill="#fff" opacity=".22"/></g>`;
}
function treePine(x, y, s = 1) {
const tier = (yb, w, ht) => `<path d="M0,${yb - ht} L${-w},${yb} Q0,${yb + 5} 0,${yb + 4} Z" fill="url(#gPineL)"/>` +
`<path d="M0,${yb - ht} L${w},${yb} Q0,${yb + 5} 0,${yb + 4} Z" fill="url(#gPineR)"/>`;
return `<g transform="translate(${f(x)},${f(y)}) scale(${s})">` + shadow(4, 1, 15, 5) +
`<rect x="-2.4" y="-12" width="4.8" height="12" rx="2" fill="url(#gTrunk)"/>` +
tier(-10, 17, 30) + tier(-26, 13, 26) + tier(-40, 9, 20) + `</g>`;
}
function bush(x, y, s = 1) {
return `<g transform="translate(${f(x)},${f(y)}) scale(${s})">` + shadow(2, 1, 15, 4.5) +
`<circle cx="-7" cy="-7" r="8" fill="url(#gCanopy)"/><circle cx="6" cy="-8" r="9" fill="url(#gCanopy)"/><circle cx="0" cy="-13" r="8" fill="url(#gCanopy)"/>` +
`<circle cx="-3" cy="-17" r="3" fill="#fff" opacity=".22"/></g>`;
}
function woman(x, y, s = 1, sari = 'url(#gSariMango)', border = '#C8553D', blouse = '#1F7356', opts = {}) {
const flip = opts.flip ? ' scale(-1,1)' : '';
return `<g transform="translate(${f(x)},${f(y)}) scale(${s})${flip}">` + shadow(1, 1, 12, 4) +
`<path d="M-11,0 C-11.5,-11 -9.5,-21 -6.2,-27 L6.2,-27 C9.5,-21 11.5,-11 11,0 Q0,3.2 -11,0 Z" fill="${sari}"/>` +
`<path d="M-11,0 Q0,3.2 11,0 L10.7,-3 Q0,0.2 -10.7,-3 Z" fill="${border}"/>` +
`<path d="M-6.4,-27 C-7.6,-31 -7,-35.5 -4.2,-37.6 L4.2,-37.6 C7,-35.5 7.6,-31 6.4,-27 Z" fill="${blouse}"/>` +
`<path d="M-6.6,-35 C-9.8,-31 -10.6,-26 -9.6,-21.5" fill="none" stroke="#A86F4B" stroke-width="3.2" stroke-linecap="round"/>` +
`<path d="M6.6,-35 C9.8,-31 10.6,-26 9.6,-21.5" fill="none" stroke="#8E5A3A" stroke-width="3.2" stroke-linecap="round"/>` +
`<path d="M2.8,-38 C7.6,-35.6 9.8,-29 8.8,-20 C4.6,-23 -1.6,-27.5 -6.4,-30.6 C-3.4,-33 -0.4,-36 2.8,-38 Z" fill="${sari}"/>` +
`<path d="M8.8,-20 C4.6,-23 -1.6,-27.5 -6.4,-30.6" fill="none" stroke="${border}" stroke-width="1.6" stroke-linecap="round"/>` +
`<rect x="-1.7" y="-41.6" width="3.4" height="4.6" rx="1.6" fill="#8E5A3A"/>` +
`<circle cx="0" cy="-46.6" r="6.3" fill="url(#gSkin)"/>` +
`<path d="M-6.5,-46 C-7,-55.9 7,-55.9 6.5,-46 C5.2,-50.6 -5.2,-50.6 -6.5,-46 Z" fill="#2A1C17"/>` +
`<circle cx="5.6" cy="-49.4" r="3.3" fill="#2A1C17"/>` +
`<circle cx="0" cy="-47.9" r=".95" fill="#D2402A"/>` +
`<ellipse cx="-2.6" cy="-52.2" rx="2" ry="1.1" fill="#fff" opacity=".22"/><ellipse cx="-2.8" cy="-44.6" rx="1.6" ry="1.2" fill="#fff" opacity=".18"/></g>`;
}
function cloud(x, y, s = 1, op = 1) {
return `<g transform="translate(${f(x)},${f(y)}) scale(${s})" opacity="${op}">` +
`<path d="M-44,0 C-56,0 -56,-18 -42,-19 C-41,-34 -20,-38 -12,-27 C-6,-44 22,-44 26,-24 C40,-28 50,-14 44,-4 C52,-1 50,8 40,8 L-40,8 C-50,8 -52,1 -44,0 Z" fill="url(#gCloud)"/>` +
`<path d="M-40,8 L40,8 C46,8 49,5 48,2 C44,6 -44,6 -50,3 C-50,6 -46,8 -40,8 Z" fill="#E6E1D6" opacity=".6"/></g>`;
}
function bird(x, y, s = 1) {
return `<path d="M${f(x - 7 * s)},${f(y)} Q${f(x - 3 * s)},${f(y - 4 * s)} ${f(x)},${f(y)} Q${f(x + 3 * s)},${f(y - 4 * s)} ${f(x + 7 * s)},${f(y)}" fill="none" stroke="#2C5E4A" stroke-width="${f(1.6 * s)}" stroke-linecap="round" opacity=".55"/>`;
}
function spline(points) {
const segs = [];
for (let i = 0; i < points.length - 1; i++) {
const p0 = points[i - 1] || points[i], p1 = points[i], p2 = points[i + 1], p3 = points[i + 2] || p2;
segs.push([p1, [p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6], [p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6], p2]);
}
return segs;
}
const bez = ([a, b, c, d], t) => { const u = 1 - t; return [u * u * u * a[0] + 3 * u * u * t * b[0] + 3 * u * t * t * c[0] + t * t * t * d[0], u * u * u * a[1] + 3 * u * u * t * b[1] + 3 * u * t * t * c[1] + t * t * t * d[1]]; };
const segD = (segs) => 'M' + f(segs[0][0][0]) + ',' + f(segs[0][0][1]) + segs.map((s) => `C${f(s[1][0])},${f(s[1][1])} ${f(s[2][0])},${f(s[2][1])} ${f(s[3][0])},${f(s[3][1])}`).join('');
function samples(segs, n = 40) {
const out = []; let L = 0, prev = null;
segs.forEach((s, si) => { for (let i = 0; i <= n; i++) { if (si > 0 && i === 0) continue; const p = bez(s, i / n); if (prev) L += Math.hypot(p[0] - prev[0], p[1] - prev[1]); out.push({ p, L, si, t: i / n }); prev = p; } });
return out;
}
function ridge(seed, { x0 = -200, x1 = 1640, y, amp = 40, step = 160, bottom = 900, fill, jitter = 0.5, tilt = 0 }) {
const r = rng(seed); const ptsA = [];
for (let x = x0; x <= x1 + step; x += step) ptsA.push([x, y + tilt * (x - x0) / (x1 - x0) + (r() - jitter) * amp * 2]);
const segs = spline(ptsA);
return `<path d="${segD(segs)}L${x1 + step},${bottom}L${x0},${bottom}Z" fill="${fill}"/>`;
}
function contours({ cx, cy, rings = 14, r0 = 30, gap = 26, seed = 3, stroke = '#fff', opacity = 0.08, sw = 1.2, squash = 0.62, n = 22 }) {
const r = rng(seed); const ph = [r() * 6, r() * 6, r() * 6]; let s = '';
const q = (v) => String(Math.round(v));
for (let k = 0; k < rings; k++) {
const R = r0 + k * gap; const amp = 0.08 + k * 0.006; const ptsA = [];
for (let i = 0; i < n; i++) {
const t = (i / n) * Math.PI * 2;
const rr = R * (1 + amp * Math.sin(2 * t + ph[0]) + amp * 0.6 * Math.sin(3 * t + ph[1] + k * 0.15) + amp * 0.4 * Math.sin(5 * t + ph[2]));
ptsA.push([cx + Math.cos(t) * rr, cy + Math.sin(t) * rr * squash]);
}
ptsA.push(ptsA[0], ptsA[1], ptsA[2]);
const segs = spline(ptsA).slice(1, n + 1);
const dd = 'M' + q(segs[0][0][0]) + ',' + q(segs[0][0][1]) + segs.map((g) => `C${q(g[1][0])},${q(g[1][1])} ${q(g[2][0])},${q(g[2][1])} ${q(g[3][0])},${q(g[3][1])}`).join('');
s += `<path d="${dd}Z"/>`;
}
return `<g fill="none" stroke="${stroke}" stroke-width="${sw}"${opacity !== 1 ? ` opacity="${opacity}"` : ''}>${s}</g>`;
}
const GRADIENTS = `
<radialGradient id="gShadow"><stop offset="0" stop-color="#143A2B" stop-opacity=".34"/><stop offset=".55" stop-color="#143A2B" stop-opacity=".14"/><stop offset="1" stop-color="#143A2B" stop-opacity="0"/></radialGradient>
<radialGradient id="gGrass" cx=".36" cy=".3" r=".85"><stop offset="0" stop-color="#CDEFD2"/><stop offset=".5" stop-color="#8ED4A2"/><stop offset="1" stop-color="#5FB283"/></radialGradient>
<linearGradient id="gGrassLip" x1="0" x2="1"><stop offset="0" stop-color="#5DB07F"/><stop offset="1" stop-color="#3A8A5C"/></linearGradient>
<linearGradient id="gSoil" x1="0" x2="1" y1="0" y2=".4"><stop offset="0" stop-color="#E2AE7E"/><stop offset=".55" stop-color="#C07C4B"/><stop offset="1" stop-color="#94532F"/></linearGradient>
<radialGradient id="gCanopy" cx=".34" cy=".28" r=".9"><stop offset="0" stop-color="#A9E3B7"/><stop offset=".45" stop-color="#55B07D"/><stop offset="1" stop-color="#25774F"/></radialGradient>
<radialGradient id="gCanopyGold" cx=".34" cy=".28" r=".9"><stop offset="0" stop-color="#FFE7A8"/><stop offset=".5" stop-color="#F2B64A"/><stop offset="1" stop-color="#C9831D"/></radialGradient>
<linearGradient id="gPineL" x1="0" x2="1"><stop offset="0" stop-color="#6CC191"/><stop offset="1" stop-color="#3E9A6C"/></linearGradient>
<linearGradient id="gPineR" x1="0" x2="1"><stop offset="0" stop-color="#2B7E56"/><stop offset="1" stop-color="#1D6443"/></linearGradient>
<linearGradient id="gTrunk" x1="0" x2="1"><stop offset="0" stop-color="#A9764C"/><stop offset="1" stop-color="#6E4428"/></linearGradient>
<linearGradient id="gWallL" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFDF7"/><stop offset="1" stop-color="#F1E4CA"/></linearGradient>
<linearGradient id="gWallR" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#EBDCBF"/><stop offset="1" stop-color="#D3BD95"/></linearGradient>
<linearGradient id="gRoofF" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F59A72"/><stop offset="1" stop-color="#D2603C"/></linearGradient>
<linearGradient id="gRoofB" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#C2502F"/><stop offset="1" stop-color="#9C3A24"/></linearGradient>
<linearGradient id="gForestT" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#4DB383"/><stop offset="1" stop-color="#2A8A5E"/></linearGradient>
<linearGradient id="gRiverT" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#7FCBDA"/><stop offset="1" stop-color="#3A8FA5"/></linearGradient>
<linearGradient id="gRiverR" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#2F7F95"/><stop offset="1" stop-color="#22677A"/></linearGradient>
<linearGradient id="gMangoT" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFDC8F"/><stop offset="1" stop-color="#F6AE33"/></linearGradient>
<linearGradient id="gMangoL" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#F7B23A"/><stop offset="1" stop-color="#E5900C"/></linearGradient>
<linearGradient id="gMangoR" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#D98A0E"/><stop offset="1" stop-color="#B86D02"/></linearGradient>
<radialGradient id="gGold" cx=".38" cy=".32" r=".8"><stop offset="0" stop-color="#FFF3BF"/><stop offset=".5" stop-color="#F7C64A"/><stop offset="1" stop-color="#D3921A"/></radialGradient>
<linearGradient id="gGoldSide" x1="0" x2="1"><stop offset="0" stop-color="#E0A126"/><stop offset="1" stop-color="#A86E0E"/></linearGradient>
<radialGradient id="gPot" cx=".36" cy=".3" r=".85"><stop offset="0" stop-color="#F8B08F"/><stop offset=".5" stop-color="#D96C46"/><stop offset="1" stop-color="#A3402A"/></radialGradient>
<radialGradient id="gSkin" cx=".38" cy=".32" r=".8"><stop offset="0" stop-color="#E2AE88"/><stop offset="1" stop-color="#9C6440"/></radialGradient>
<linearGradient id="gSariMango" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFD06A"/><stop offset="1" stop-color="#EE9412"/></linearGradient>
<linearGradient id="gSariTeal" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#6ACBCF"/><stop offset="1" stop-color="#26818B"/></linearGradient>
<linearGradient id="gSariPlum" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#DE97C0"/><stop offset="1" stop-color="#93437A"/></linearGradient>
<linearGradient id="gSariLeaf" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#9BDCAB"/><stop offset="1" stop-color="#36915F"/></linearGradient>
<linearGradient id="gSariTerra" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F6A585"/><stop offset="1" stop-color="#C24F35"/></linearGradient>
<linearGradient id="gCloud" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#F3F0E8"/></linearGradient>
<linearGradient id="gWoodT" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#E6B987"/><stop offset="1" stop-color="#C98F5A"/></linearGradient>
<linearGradient id="gWoodL" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#C98F5A"/><stop offset="1" stop-color="#AE7543"/></linearGradient>
<linearGradient id="gWoodR" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9A6338"/><stop offset="1" stop-color="#7C4C29"/></linearGradient>
<linearGradient id="gBoard" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#2F7056"/><stop offset="1" stop-color="#1B4A39"/></linearGradient>
<linearGradient id="gStoneT" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FAF4E6"/><stop offset="1" stop-color="#E7DAC0"/></linearGradient>
<linearGradient id="gInk" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#3E5F51"/><stop offset="1" stop-color="#12302A"/></linearGradient>
<linearGradient id="gJute" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F0D9A8"/><stop offset="1" stop-color="#C49A5C"/></linearGradient>
<radialGradient id="gSun" cx=".4" cy=".38" r=".7"><stop offset="0" stop-color="#FFF1C2"/><stop offset=".6" stop-color="#FFD067"/><stop offset="1" stop-color="#F7B23A"/></radialGradient>
<radialGradient id="gGlow"><stop offset="0" stop-color="#FFD98A" stop-opacity=".65"/><stop offset=".5" stop-color="#FFE3A8" stop-opacity=".22"/><stop offset="1" stop-color="#FFE9B8" stop-opacity="0"/></radialGradient>
<radialGradient id="gHalo"><stop offset="0" stop-color="#F4A41E" stop-opacity=".55"/><stop offset="1" stop-color="#F4A41E" stop-opacity="0"/></radialGradient>
`;
return {f,E,D,P,pts,poly,flat,rng,origin,pointer,box,cyl,shadow,island,treeRound,treePine,bush,woman,cloud,bird,spline,bez,segD,samples,ridge,contours,GRADIENTS};})();
M.terraces=(()=>{
const S = 20;                         // px per world unit
const LIGHT = '#FFF6DE';              // warm highlight tint
const SHADE = '#3B2A52';              // cool shadow tint (keeps shadows from going muddy)
const r1 = n => { const v = Math.round(n * 10) / 10; return Object.is(v, -0) ? 0 : v; };
const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const toHex = a => '#' + a.map(v => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0')).join('');
const mix = (a, b, t) => { const A = hex(a), B = hex(b); return toHex(A.map((v, i) => v + (B[i] - v) * t)); };
const pt = (x, y, z = 0) => [(x - y) * S, (x + y) * S / 2 - z * S];
const P = a => a.map(p => r1(p[0]) + ',' + r1(p[1])).join(' ');
const DEFS = new Map();
const def = (id, s) => { id = 'tz' + id; if (!DEFS.has(id)) DEFS.set(id, s.split('ID').join(id)); return `url(#${id})`; };
const lg = c => def('l' + c.slice(1), `<linearGradient id="ID"><stop offset="0" stop-color="${mix(c, LIGHT, .3)}"/><stop offset=".5" stop-color="${c}"/><stop offset="1" stop-color="${mix(c, SHADE, .28)}"/></linearGradient>`);
const rg = c => def('r' + c.slice(1), `<radialGradient id="ID" cx=".36" cy=".3" r=".8"><stop offset="0" stop-color="${mix(c, LIGHT, .45)}"/><stop offset=".55" stop-color="${c}"/><stop offset="1" stop-color="${mix(c, SHADE, .3)}"/></radialGradient>`);
def('sh', `<radialGradient id="ID"><stop offset="0" stop-color="#1F3A2C" stop-opacity=".42"/><stop offset=".6" stop-color="#1F3A2C" stop-opacity=".16"/><stop offset="1" stop-color="#1F3A2C" stop-opacity="0"/></radialGradient>`);
const tone = c => (typeof c === 'string' ? { t: mix(c, LIGHT, .34), l: mix(c, LIGHT, .1), r: mix(c, SHADE, .2) } : c);
const poly = (q, fill, extra = '') => `<polygon points="${P(q)}" fill="${fill}"${extra ? ' ' + extra : ''}/>`;
const seam = fill => `stroke="${fill}" stroke-width=".8" stroke-linejoin="round"`;
const faceY = (x0, x1, y, z0, z1) => [pt(x0, y, z0), pt(x1, y, z0), pt(x1, y, z1), pt(x0, y, z1)];
const faceX = (x, y0, y1, z0, z1) => [pt(x, y0, z0), pt(x, y1, z0), pt(x, y1, z1), pt(x, y0, z1)];
const faceZ = (x0, x1, y0, y1, z) => [pt(x0, y0, z), pt(x1, y0, z), pt(x1, y1, z), pt(x0, y1, z)];
function box(x, y, z, w, d, h, c) {
const t = tone(c);
return poly(faceY(x, x + w, y + d, z, z + h), t.l, seam(t.l)) +
poly(faceX(x + w, y, y + d, z, z + h), t.r, seam(t.r)) +
poly(faceZ(x, x + w, y, y + d, z + h), t.t, seam(t.t));
}
function cyl(x, y, z, r, h, c, top) {
const [cx, cy] = pt(x, y, z), rx = r * S * Math.SQRT2, ry = rx / 2, ty = cy - h * S;
return `<path d="M${r1(cx - rx)} ${r1(ty)}V${r1(cy)}A${r1(rx)} ${r1(ry)} 0 0 0 ${r1(cx + rx)} ${r1(cy)}V${r1(ty)}Z" fill="${lg(c)}"/>` +
`<ellipse cx="${r1(cx)}" cy="${r1(ty)}" rx="${r1(rx)}" ry="${r1(ry)}" fill="${top || mix(c, LIGHT, .4)}"/>`;
}
function disc(x, y, z, r, fill, extra = '') {
const [cx, cy] = pt(x, y, z), rx = r * S * Math.SQRT2;
return `<ellipse cx="${r1(cx)}" cy="${r1(cy)}" rx="${r1(rx)}" ry="${r1(rx / 2)}" fill="${fill}"${extra ? ' ' + extra : ''}/>`;
}
function shadow(x, y, z, r, o = 1) {
const [cx, cy] = pt(x, y, z), rx = r * S * 1.55;
return `<ellipse cx="${r1(cx + rx * .22)}" cy="${r1(cy + rx * .08)}" rx="${r1(rx)}" ry="${r1(rx * .46)}" fill="url(#tzsh)"${o !== 1 ? ` opacity="${o}"` : ''}/>`;
}
function roundPoly(Q, r) {
let d = '';
const n = Q.length;
for (let i = 0; i < n; i++) {
const p0 = Q[(i - 1 + n) % n], p1 = Q[i], p2 = Q[(i + 1) % n];
const v1 = [p0[0] - p1[0], p0[1] - p1[1]], v2 = [p2[0] - p1[0], p2[1] - p1[1]];
const l1 = Math.hypot(v1[0], v1[1]), l2 = Math.hypot(v2[0], v2[1]);
const rr = Math.min(r, l1 / 2, l2 / 2);
const a = [p1[0] + v1[0] / l1 * rr, p1[1] + v1[1] / l1 * rr], b = [p1[0] + v2[0] / l2 * rr, p1[1] + v2[1] / l2 * rr];
d += (i ? 'L' : 'M') + r1(a[0]) + ' ' + r1(a[1]) + 'Q' + r1(p1[0]) + ' ' + r1(p1[1]) + ' ' + r1(b[0]) + ' ' + r1(b[1]);
}
return d + 'Z';
}
const SKIN = ['#C98C5E', '#B87B50', '#D39A6C'];
const HAIR = '#2A1C19';
function person(x, y, z, o = {}) {
const [px, py] = pt(x, y, z);
const s = o.s || 1, c = o.c || '#17A398', skin = o.skin || SKIN[0], seated = !!o.seated;
const bh = seated ? 18.5 : 28, bw = seated ? 11.5 : 9, hy = -(bh + 7.6);
let g = `<g transform="translate(${r1(px)} ${r1(py)})${s !== 1 ? ` scale(${s})` : ''}">`;
g += `<ellipse cx="4" cy=".5" rx="${bw + 4}" ry="${r1((bw + 4) * .42)}" fill="url(#tzsh)"/>`;
g += `<path d="M${-bw} -1C${-bw} ${r1(-bh * .5)} ${r1(-6.6)} ${r1(-bh * .86)} -5.2 ${r1(-bh + .5)}Q0 ${r1(-bh - 4)} 5.2 ${r1(-bh + .5)}C6.6 ${r1(-bh * .86)} ${bw} ${r1(-bh * .5)} ${bw} -1Q0 3.6 ${-bw} -1Z" fill="${lg(c)}"/>`;
if (o.man) {
g += `<path d="M-5.2 ${r1(-bh + .5)}Q0 ${r1(-bh - 4)} 5.2 ${r1(-bh + .5)}C6.5 ${r1(-bh * .82)} 7.6 ${r1(-bh * .6)} 8 ${r1(-bh * .44)}Q0 ${r1(-bh * .34)} -8 ${r1(-bh * .44)}C-7.6 ${r1(-bh * .6)} -6.5 ${r1(-bh * .82)} -5.2 ${r1(-bh + .5)}Z" fill="${lg(o.shirt || '#FFFDF6')}"/>`;
} else {
g += `<path d="M4.6 ${r1(-bh + .4)}C2 ${r1(-bh * .72)} ${r1(-bw * .5)} ${r1(-bh * .46)} ${-bw} ${r1(-bh * .36)}L${-bw} ${r1(-bh * .14)}C${r1(-bw * .2)} ${r1(-bh * .3)} 5 ${r1(-bh * .6)} 6.2 ${r1(-bh + 3.6)}Z" fill="${mix(c, LIGHT, .38)}" opacity=".9"/>`;
}
g += `<path d="M${-bw} -1Q0 3.6 ${bw} -1" fill="none" stroke="${o.border || (o.man ? mix(c, SHADE, .3) : '#F6C552')}" stroke-width="${o.man ? 1.1 : 1.6}" stroke-linecap="round"/>`;
if (o.hold) g += `<rect x="-1" y="${r1(-bh * .72)}" width="8" height="6" rx="1" fill="${o.hold}" transform="rotate(-8)"/>`;
g += `<path d="M5.2 ${r1(-bh + 3)}Q${seated ? 9 : 8.6} ${r1(-bh * .66)} ${o.hold ? 4.5 : 6.2} ${r1(-bh * (o.hold ? .58 : .42))}" fill="none" stroke="${mix(skin, SHADE, .1)}" stroke-width="2.7" stroke-linecap="round"/>`;
g += `<rect x="-1.7" y="${r1(hy + 4)}" width="3.4" height="4.4" rx="1.4" fill="${mix(skin, SHADE, .16)}"/>`;
g += `<circle cx="0" cy="${r1(hy)}" r="5.7" fill="${rg(skin)}"/>`;
g += `<path d="M-5.8 ${r1(hy + .9)}A5.8 5.8 0 0 1 5.8 ${r1(hy + .9)}Q3.4 ${r1(hy - 2.9)} 0 ${r1(hy - 3.1)}Q-3.4 ${r1(hy - 2.9)} -5.8 ${r1(hy + .9)}Z" fill="${HAIR}"/>`;
if (!o.man) g += `<circle cx="${o.flip ? 4.9 : -4.9}" cy="${r1(hy - 4.5)}" r="2.7" fill="${HAIR}"/>`;
if (o.towel) g += `<path d="M-6.2 ${r1(hy - .6)}A6.2 6.2 0 0 1 6.2 ${r1(hy - .6)}Q4 ${r1(hy - 4.4)} 0 ${r1(hy - 4.6)}Q-4 ${r1(hy - 4.4)} -6.2 ${r1(hy - .6)}Z" fill="${o.towel}"/><path d="M-5.8 ${r1(hy - .4)}q-1.6 4 -.6 7" fill="none" stroke="${o.towel}" stroke-width="2.2" stroke-linecap="round"/>`;
g += `<circle cx="-2" cy="${r1(hy + 1.5)}" r=".72" fill="#3A241C"/><circle cx="2.1" cy="${r1(hy + 1.5)}" r=".72" fill="#3A241C"/>`;
return g + '</g>';
}
function tree(x, y, z, o = {}) {
const [px, py] = pt(x, y, z), s = o.s || 1, c = o.c || '#4FAE77', c2 = o.c2 || mix(c, '#1E6B50', .4);
return `<g transform="translate(${r1(px)} ${r1(py)})${s !== 1 ? ` scale(${s})` : ''}">` +
`<ellipse cx="10" cy="3" rx="24" ry="10" fill="url(#tzsh)"/>` +
`<path d="M-3.2 1Q-2 -12 -2.4 -25H2.4Q2 -12 3.2 1Q0 2.6 -3.2 1Z" fill="${lg('#9C6B40')}"/>` +
`<circle cx="-11.5" cy="-31" r="12.5" fill="${rg(c2)}"/>` +
`<circle cx="12.5" cy="-33" r="12" fill="${rg(c2)}"/>` +
`<circle cx="0" cy="-43" r="17.5" fill="${rg(c)}"/>` +
`<circle cx="-6" cy="-54" r="9.5" fill="${rg(mix(c, LIGHT, .14))}"/>` +
(o.fruit ? [[-15, -27], [-6, -31], [5, -28], [14, -31], [-11, -40], [9, -41], [0, -36]].map(([fx, fy]) => `<ellipse cx="${fx}" cy="${fy}" rx="2.5" ry="3.3" fill="${rg(o.fruit)}" transform="rotate(16 ${fx} ${fy})"/>`).join('') : '') +
`</g>`;
}
function palm(x, y, z, o = {}) {
const [px, py] = pt(x, y, z), s = o.s || 1, c = '#3F9C68', c2 = '#2B7F56';
let g = `<g transform="translate(${r1(px)} ${r1(py)})${s !== 1 ? ` scale(${s})` : ''}">` +
`<ellipse cx="8" cy="2" rx="16" ry="6.5" fill="url(#tzsh)"/>` +
`<path d="M-2.6 1C-1 -22 -3.6 -44 1.4 -66L4.8 -65.4C.6 -44 3.4 -22 3 1Q0 2.4 -2.6 1Z" fill="${lg('#A87B4F')}"/>`;
[[-150, c2, 19], [-28, c2, 19], [-176, c, 21], [-4, c, 21], [-122, c, 19], [-58, c, 19], [-90, mix(c, LIGHT, .16), 18]].forEach(([a, col, len]) => {
g += `<path d="M0 0Q${len * .55} ${-len * .34} ${len} ${len * .1}Q${len * .5} ${len * .02} 0 0Z" fill="${col}" transform="translate(3 -66) rotate(${a})"/>`;
});
return g + `<circle cx="3" cy="-66" r="3.4" fill="${rg('#9C6B40')}"/></g>`;
}
function bush(x, y, z, o = {}) {
const [px, py] = pt(x, y, z), s = o.s || 1, c = o.c || '#4FAE77';
return `<g transform="translate(${r1(px)} ${r1(py)})${s !== 1 ? ` scale(${s})` : ''}">` +
`<ellipse cx="4" cy="1" rx="12" ry="4.6" fill="url(#tzsh)"/>` +
`<circle cx="-5" cy="-4.5" r="5.6" fill="${rg(mix(c, '#1E6B50', .35))}"/><circle cx="5" cy="-4" r="5" fill="${rg(mix(c, '#1E6B50', .2))}"/><circle cx="0" cy="-8" r="6.2" fill="${rg(c)}"/>` +
(o.flower ? `<circle cx="-2.5" cy="-10.5" r="1.5" fill="${o.flower}"/><circle cx="3.5" cy="-7" r="1.5" fill="${o.flower}"/><circle cx="-5.5" cy="-5" r="1.3" fill="${o.flower}"/>` : '') + '</g>';
}
function millet(x, y, z, o = {}) {
const [px, py] = pt(x, y, z), s = o.s || 1;
let g = `<g transform="translate(${r1(px)} ${r1(py)})${s !== 1 ? ` scale(${s})` : ''}">`;
[[-6, -13, -8], [0, -17, 2], [6, -14, 9], [-2.5, -11, -3], [3.5, -11.5, 5]].forEach(([dx, h, lean]) => {
g += `<path d="M${dx} 0Q${dx + lean * .2} ${h * .6} ${dx + lean * .5} ${h}" fill="none" stroke="#5FA35D" stroke-width="1.3" stroke-linecap="round"/>` +
`<ellipse cx="${r1(dx + lean * .62)}" cy="${r1(h - 3.2)}" rx="2.1" ry="4.4" fill="${rg('#EDB23C')}" transform="rotate(${lean * 1.6} ${r1(dx + lean * .62)} ${r1(h - 3.2)})"/>`;
});
return g + '</g>';
}
const tuft = (sx, sy, c = '#6FB36A') => `<path d="M${sx} ${sy}l-2.6-5M${sx} ${sy}l.2-6.4M${sx} ${sy}l3-4.6" fill="none" stroke="${c}" stroke-width="1.3" stroke-linecap="round"/>`;
const blossom = (sx, sy, c = '#FFFFFF') => `<circle cx="${sx}" cy="${sy}" r="1.7" fill="${c}"/><circle cx="${sx}" cy="${sy}" r=".7" fill="#F2B63D"/>`;
function coinStack(x, y, z, n) {
const [cx, cy] = pt(x, y, z), rx = 7.4, ry = 3.7, h = n * 3.1;
let g = `<ellipse cx="${r1(cx + 3)}" cy="${r1(cy + 1)}" rx="11" ry="5" fill="url(#tzsh)"/>` +
`<path d="M${r1(cx - rx)} ${r1(cy - h)}V${r1(cy)}A${rx} ${ry} 0 0 0 ${r1(cx + rx)} ${r1(cy)}V${r1(cy - h)}Z" fill="${lg('#EFAF32')}"/>`;
for (let i = 1; i < n; i++) g += `<path d="M${r1(cx - rx)} ${r1(cy - i * 3.1)}A${rx} ${ry} 0 0 0 ${r1(cx + rx)} ${r1(cy - i * 3.1)}" fill="none" stroke="#B9791A" stroke-width=".7" opacity=".7"/>`;
return g + `<ellipse cx="${r1(cx)}" cy="${r1(cy - h)}" rx="${rx}" ry="${ry}" fill="#FFE08A"/><ellipse cx="${r1(cx)}" cy="${r1(cy - h)}" rx="${rx - 2.2}" ry="${ry - 1.2}" fill="none" stroke="#E0A02A" stroke-width=".8"/>`;
}
const rupeeCoin = (sx, sy, r = 9, cls = '') => `<g${cls ? ` class="${cls}"` : ''}><circle cx="${sx}" cy="${sy}" r="${r}" fill="${rg('#F6BE3F')}"/><circle cx="${sx}" cy="${sy}" r="${r - 2.2}" fill="none" stroke="#FFE9A8" stroke-width="1"/><text x="${sx}" y="${r1(sy + r * .38)}" font-family="Inter,Arial,sans-serif" font-size="${r1(r * 1.05)}" font-weight="700" fill="#8A5A0B" text-anchor="middle">₹</text></g>`;
function sack(x, y, z, c = '#E3CB9C', s = 1) {
const [px, py] = pt(x, y, z);
return `<g transform="translate(${r1(px)} ${r1(py)})${s !== 1 ? ` scale(${s})` : ''}"><ellipse cx="3" cy="1" rx="11" ry="4.6" fill="url(#tzsh)"/>` +
`<path d="M-7.5 0C-10 -6 -8.5 -13 -4.5 -15.5L-5.6 -19Q0 -21 5.6 -19L4.5 -15.5C8.5 -13 10 -6 7.5 0Q0 3 -7.5 0Z" fill="${lg(c)}"/>` +
`<path d="M-4.8 -15.6Q0 -13.6 4.8 -15.6" fill="none" stroke="${mix(c, SHADE, .4)}" stroke-width="1.2" stroke-linecap="round"/></g>`;
}
const sparkle = (sx, sy, r, cls = '') => `<path${cls ? ` class="${cls}"` : ''} d="M${sx} ${r1(sy - r)}Q${sx} ${sy} ${r1(sx + r)} ${sy}Q${sx} ${sy} ${sx} ${r1(sy + r)}Q${sx} ${sy} ${r1(sx - r)} ${sy}Q${sx} ${sy} ${sx} ${r1(sy - r)}Z" fill="#F6C552"/>`;
const WALL = { t: '#FFF9EC', l: '#FCF1DC', r: '#E7D3B2' };
const ROOF = '#DE6A45';
function gableX(x, y, z, w, d, rh, c, e = .16) {
const t = tone(c), x0 = x - e, x1 = x + w + e, y0 = y - e, y1 = y + d + e, ym = y + d / 2;
const edge = mix(c, SHADE, .34);
let g = poly([pt(x + w, y, z), pt(x + w, y + d, z), pt(x + w, ym, z + rh)], WALL.r);   // gable wall
g += poly([pt(x1, y0, z - .05), pt(x1, ym, z + rh), pt(x1, ym, z + rh - .1), pt(x1, y0, z - .16)], edge);
g += poly([pt(x0, y1, z - .12), pt(x1, y1, z - .12), pt(x1, y1, z), pt(x0, y1, z)], edge);
g += poly([pt(x1, y1, z - .12), pt(x1, ym, z + rh - .12), pt(x1, ym, z + rh), pt(x1, y1, z)], mix(c, SHADE, .46));
g += poly([pt(x0, y1, z), pt(x1, y1, z), pt(x1, ym, z + rh), pt(x0, ym, z + rh)], t.l, seam(t.l));
for (let i = 1; i <= 3; i++) {             // tile courses
const f = i / 4, yy = y1 + (ym - y1) * f, zz = z + rh * f;
g += `<polyline points="${P([pt(x0, yy, zz), pt(x1, yy, zz)])}" fill="none" stroke="${mix(c, LIGHT, .3)}" stroke-width=".9" opacity=".75"/>`;
}
g += `<polyline points="${P([pt(x0, ym, z + rh), pt(x1, ym, z + rh)])}" fill="none" stroke="${mix(c, LIGHT, .45)}" stroke-width="1.6" stroke-linecap="round"/>`;
return g;
}
const doorY = (x0, x1, y, z0, z1, c = '#1E6B50') => poly(faceY(x0, x1, y, z0, z1), c) + `<polyline points="${P([pt(x0, y, z1), pt(x1, y, z1)])}" stroke="${mix(c, SHADE, .3)}" stroke-width="1" fill="none"/>`;
const winY = (x0, x1, y, z0, z1) => poly(faceY(x0, x1, y, z0, z1), '#BFE6E4', `stroke="#FFFFFF" stroke-width="1.1" stroke-linejoin="round"`);
const winX = (x, y0, y1, z0, z1) => poly(faceX(x, y0, y1, z0, z1), '#8FC4C6', `stroke="#F1E3C6" stroke-width="1.1" stroke-linejoin="round"`);
const HW = 104, HH = 52, RC = 20;
const LEN = Math.hypot(HW, HH), ux = HW / LEN, uy = HH / LEN;
const cL = [-HW + RC * ux, RC * uy], aB = [-RC * ux, HH - RC * uy], cB = [RC * ux, HH - RC * uy], aR = [HW - RC * ux, RC * uy];
const mL = [-HW + RC * ux / 2, 0], mR = [HW - RC * ux / 2, 0];
const qL = [(-HW + cL[0]) / 2, cL[1] / 2], qR = [(HW + aR[0]) / 2, aR[1] / 2];
const fwd = h => `M${r1(mL[0])} ${r1(h)}Q${r1(qL[0])} ${r1(qL[1] + h)} ${r1(cL[0])} ${r1(cL[1] + h)}L${r1(aB[0])} ${r1(aB[1] + h)}Q0 ${r1(HH + h)} ${r1(cB[0])} ${r1(cB[1] + h)}L${r1(aR[0])} ${r1(aR[1] + h)}Q${r1(qR[0])} ${r1(qR[1] + h)} ${r1(mR[0])} ${r1(h)}`;
const rev = h => `L${r1(mR[0])} ${r1(h)}Q${r1(qR[0])} ${r1(qR[1] + h)} ${r1(aR[0])} ${r1(aR[1] + h)}L${r1(cB[0])} ${r1(cB[1] + h)}Q0 ${r1(HH + h)} ${r1(aB[0])} ${r1(aB[1] + h)}L${r1(cL[0])} ${r1(cL[1] + h)}Q${r1(qL[0])} ${r1(qL[1] + h)} ${r1(mL[0])} ${r1(h)}Z`;
const band = (h1, h2, fill, extra = '') => `<path d="${fwd(h1)}${rev(h2)}" fill="${fill}"${extra ? ' ' + extra : ''}/>`;
const wallGrad = (id, l, r) => def(id, `<linearGradient id="ID" gradientUnits="userSpaceOnUse" x1="${-HW}" x2="${HW}" y1="0" y2="0"><stop offset="0" stop-color="${mix(l, LIGHT, .16)}"/><stop offset=".43" stop-color="${l}"/><stop offset=".57" stop-color="${r}"/><stop offset="1" stop-color="${mix(r, SHADE, .1)}"/></linearGradient>`);
const TOP = roundPoly([[-HW, 0], [0, -HH], [HW, 0], [0, HH]], RC);
const TOP_IN = roundPoly([[-HW + 13, 0], [0, -HH + 6.5], [HW - 13, 0], [0, HH - 6.5]], RC - 5);
const STAGE = { W: 1400, H: 560, x1: 115, pitch: 234, y1: 400, rise: 34, vb: [-124, -172, 248, 256] };
const STRATA = [300, 352, 412, 478];     // absolute scene heights, so the layers of earth line up across terraces
function terrace(k, o) {
const yk = STAGE.y1 - STAGE.rise * (k - 1);
const items = [];
const add = (depth, s) => items.push({ depth, s, i: items.length });
o.build(add);
const dio = items.sort((a, b) => a.depth - b.depth || a.i - b.i).map(i => i.s).join('');
def('gTop', `<linearGradient id="ID" gradientUnits="userSpaceOnUse" x1="-70" y1="-46" x2="64" y2="48"><stop offset="0" stop-color="#CFEBAD"/><stop offset="1" stop-color="#98CF84"/></linearGradient>`);
const lip = wallGrad('wLip', '#86C472', '#5FA35D');
const soil = [wallGrad('wS0', '#F2CBA2', '#DCAB80'), wallGrad('wS1', '#EDBB90', '#D49A6E'), wallGrad('wS2', '#E6AD80', '#CB8B5F')];
const end = STAGE.H - yk + 6;
const cuts = [9, ...STRATA.map(s => s - yk).filter(h => h > 26 && h < end - 14), end];
let wall = '';
for (let i = 0; i < cuts.length - 1; i++) {
const gi = STRATA.findIndex(s => s - yk === cuts[i]);        // -1 for the first band
wall += band(cuts[i] - .5, cuts[i + 1], soil[(gi + 1) % 3]);
}
wall += band(9, 13.5, '#7A4A2C', 'opacity=".2"');           // contact shadow under the turf
wall += band(0, 9.5, lip);
wall += `<path d="${fwd(9.5)}" fill="none" stroke="#4E8F52" stroke-width="1" opacity=".45"/>`;
let top = `<path class="jr-top" d="${TOP}" fill="url(#tzgTop)"/><path d="${TOP_IN}" fill="none" stroke="#FFFFFF" stroke-opacity=".42" stroke-width="1.5"/>`;
const a = o.pathFrom === 'centre' ? -14 : -93, b = o.pathTo === 'centre' ? 16 : 93;
const m = (a + b) / 2, q = (b - a) / 4;
const sand = `M${a} -1C${r1(a + q * .6)} -9.5 ${r1(m - q * .6)} -3 ${m} -5.6C${r1(m + q * .6)} -8.5 ${r1(b - q * .6)} -1.6 ${b} -3` +
`Q${b + (o.pathTo === 'centre' ? 9 : 5)} 1 ${b} 5C${r1(b - q * .6)} 12 ${r1(m + q * .6)} 5 ${m} 8.4C${r1(m - q * .6)} 12.4 ${r1(a + q * .6)} 2.6 ${a} 6Q${a - (o.pathFrom === 'centre' ? 9 : 5)} 2.5 ${a} -1Z`;
top += `<path d="${sand}" fill="#F7E8C4" stroke="#E5CD9B" stroke-width="1"/>`;
top += (o.pebbles || []).map(([sx, sy]) => `<ellipse cx="${sx}" cy="${sy}" rx="2.2" ry="1.2" fill="#E2CA98"/>`).join('');
let stones = '';
if (k < 6) {
[[HW + 5.5, -7.5], [HW + 19.5, -25]].forEach(([sx, sy]) => {
stones += `<g class="jr-stone"><path d="M${sx - 13} ${sy}l13 -6.5 13 6.5v5.4l-13 6.5 -13 -6.5z" class="jr-stone-s" stroke-linejoin="round" stroke-width="1.6"/><path d="M${sx - 13} ${sy}l13 -6.5 13 6.5 -13 6.5z" class="jr-stone-t" stroke-linejoin="round" stroke-width="1.6"/></g>`;
});
}
return {
k, yk, cx: STAGE.x1 + STAGE.pitch * (k - 1), you: o.you,
inner: `<g class="jr-wall">${wall}</g>${top}<path class="jr-glow" d="${TOP}" fill="none"/>${stones}<g transform="scale(1.25)">${dio}</g>`,
dio, top
};
}
const YOU_VB = [-30, -76, 60, 90];
function youRing() {
return `<ellipse class="jr-you-ring" cx="0" cy="1" rx="22" ry="10" fill="none" stroke="#D4317C" stroke-width="1.6"/>` +
`<ellipse cx="0" cy="1" rx="17" ry="7.6" fill="#D4317C" opacity=".16"/>`;
}
function youFig() {
const c = '#D4317C', skin = '#C98C5E';
return `<g class="jr-you-fig"><ellipse cx="5" cy="1" rx="17" ry="7" fill="url(#tzsh)"/>` +
`<path d="M-13 -1C-13 -19 -9.6 -35 -7.6 -40Q0 -46 7.6 -40C9.6 -35 13 -19 13 -1Q0 5.4 -13 -1Z" fill="${lg(c)}"/>` +
`<path d="M6.6 -40.6C3 -30 -7 -19 -13 -15L-13 -6C-3 -12 7 -24 9 -35Z" fill="${mix(c, LIGHT, .4)}" opacity=".92"/>` +
`<path d="M-13 -1Q0 5.4 13 -1" fill="none" stroke="#F6C552" stroke-width="2.3" stroke-linecap="round"/>` +
`<path d="M-12.4 -6.6Q0 -.6 12.4 -6.6" fill="none" stroke="#F6C552" stroke-width=".9" stroke-linecap="round" opacity=".8"/>` +
`<path d="M7.6 -37Q12.6 -28 9 -17" fill="none" stroke="${mix(skin, SHADE, .1)}" stroke-width="3.8" stroke-linecap="round"/>` +
`<path d="M-7.6 -37Q-12.6 -28 -9 -17" fill="none" stroke="${mix(skin, SHADE, .16)}" stroke-width="3.8" stroke-linecap="round"/>` +
`<circle cx="9.2" cy="-17" r="1.5" fill="#F6C552"/><circle cx="-9.2" cy="-17" r="1.5" fill="#F6C552"/>` +
`<rect x="-2.4" y="-46" width="4.8" height="6.2" rx="2" fill="${mix(skin, SHADE, .16)}"/>` +
`<circle cx="0" cy="-52" r="8.2" fill="${rg(skin)}"/>` +
`<path d="M-8.3 -50.6A8.3 8.3 0 0 1 8.3 -50.6Q5 -56 0 -56.2Q-5 -56 -8.3 -50.6Z" fill="${HAIR}"/>` +
`<circle cx="-7" cy="-58.4" r="3.8" fill="${HAIR}"/><circle cx="-8.2" cy="-60.6" r="1.7" fill="#FFFFFF"/><circle cx="-5.4" cy="-61.6" r="1.4" fill="#FFF1D6"/>` +
`<circle cx="-2.9" cy="-51" r=".95" fill="#3A241C"/><circle cx="3.1" cy="-51" r=".95" fill="#3A241C"/><circle cx=".1" cy="-54.3" r=".9" fill="#C62839"/>` +
`<path d="M-2.4 -47.8Q.1 -45.9 2.6 -47.8" fill="none" stroke="#7A3320" stroke-width=".9" stroke-linecap="round"/>` +
`<circle cx="-8" cy="-48.6" r="1.05" fill="#F6C552"/><circle cx="8" cy="-48.6" r="1.05" fill="#F6C552"/></g>`;
}
function isletOf(t) {
const lip = wallGrad('wLip', '#86C472', '#5FA35D'), s0 = wallGrad('wS0', '#F2CBA2', '#DCAB80'), s1 = wallGrad('wS1', '#EDBB90', '#D49A6E'), s2 = wallGrad('wS2', '#E6AD80', '#CB8B5F');
const wall = band(30, 46, s2) + band(18, 31, s1) + band(8.5, 19, s0) + band(9, 13.5, '#7A4A2C', 'opacity=".2"') + band(0, 9.5, lip);
return `<ellipse cx="8" cy="${HH + 62}" rx="${r1(HW * .86)}" ry="15" fill="url(#tzsh)"/>` + wall + t.top + `<g transform="scale(1.25)">${t.dio}</g>`;
}
function stageBg() {
const { W, H } = STAGE;
def('jSun', `<radialGradient id="ID"><stop offset="0" stop-color="#FFD98A" stop-opacity=".78"/><stop offset=".45" stop-color="#FFD98A" stop-opacity=".26"/><stop offset="1" stop-color="#FFD98A" stop-opacity="0"/></radialGradient>`);
def('jH1', `<linearGradient id="ID" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#DCEBD2"/><stop offset="1" stop-color="#EEF3E2" stop-opacity="0"/></linearGradient>`);
def('jH2', `<linearGradient id="ID" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#C4DEC2"/><stop offset="1" stop-color="#E4EEDB" stop-opacity="0"/></linearGradient>`);
def('jH3', `<linearGradient id="ID" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#A6CEAB"/><stop offset="1" stop-color="#D5E7CF" stop-opacity="0"/></linearGradient>`);
const cloud = (x, y, s, o) => `<g transform="translate(${x} ${y}) scale(${s})" opacity="${o}"><ellipse cx="0" cy="0" rx="46" ry="15" fill="#FFFFFF"/><ellipse cx="-20" cy="-10" rx="22" ry="15" fill="#FFFFFF"/><ellipse cx="10" cy="-15" rx="27" ry="19" fill="#FFFFFF"/><ellipse cx="34" cy="-5" rx="18" ry="12" fill="#FFFFFF"/></g>`;
const bird = (x, y, s) => `<path d="M${x} ${y}q${5 * s} ${-5 * s} ${9 * s} 0q${4 * s} ${-5 * s} ${9 * s} 0" fill="none" stroke="#7FA48B" stroke-width="1.5" stroke-linecap="round"/>`;
def('jFar', `<linearGradient id="ID" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#EFD9BC"/><stop offset="1" stop-color="#F3E6CE" stop-opacity="0"/></linearGradient>`);
const far = (x, y, s, palmTree) => `<g transform="translate(${x} ${y}) scale(${s})" opacity=".8"><path d="M-40 0L0 20L40 0V120H-40Z" fill="url(#tzjFar)"/><path d="M-40 0L0 -20L40 0L0 20Z" fill="#D5E7C4" stroke="#D5E7C4" stroke-width="5" stroke-linejoin="round"/>` +
(palmTree ? `<path d="M-7 -2q1 -16 -1 -30" stroke="#C9B79A" stroke-width="2.4" fill="none" stroke-linecap="round"/><g fill="#B5D3AE"><path d="M-8 -32q-9 -6 -17 0q9 -1 17 0zM-8 -32q9 -6 17 0q-9 -1 -17 0zM-8 -32q-3 -10 -12 -12q5 6 12 12zM-8 -32q3 -10 12 -12q-5 6 -12 12z"/></g>` : `<path d="M4 -2v-12" stroke="#C9B79A" stroke-width="2.6" stroke-linecap="round"/><circle cx="4" cy="-21" r="10" fill="#B9D8B2"/><circle cx="-3" cy="-15" r="7" fill="#C4DFBC"/><circle cx="11" cy="-15" r="6.5" fill="#AFD1AB"/>`) + `</g>`;
const SUN = [1150, -30];
const sky = `<circle cx="${SUN[0]}" cy="${SUN[1]}" r="310" fill="url(#tzjSun)"/><circle cx="${SUN[0]}" cy="${SUN[1]}" r="64" fill="#FFDF8E"/><circle cx="${SUN[0]}" cy="${SUN[1]}" r="64" fill="none" stroke="#FFF6DE" stroke-width="2" opacity=".8"/>` +
cloud(206, 150, .95, .9) + cloud(585, 96, .7, .8) + cloud(905, 60, .58, .7) + cloud(30, 280, .5, .6) +
bird(408, 176, 1) + bird(446, 158, .7) + bird(770, 150, .8) + far(232, 372, .9) + far(466, 318, .8, 1) + far(700, 300, .95) + far(934, 246, .8, 1) + far(1168, 232, .9);
const hills = `<path d="M0 372C90 338 190 356 300 322C420 284 520 320 640 280C760 240 860 262 980 216C1100 170 1240 196 1400 132V${H}H0Z" fill="url(#tzjH1)"/>` +
`<path d="M0 432C120 396 230 420 360 382C500 340 600 372 740 330C880 288 1000 318 1120 272C1230 230 1320 246 1400 214V${H}H0Z" fill="url(#tzjH2)"/>` +
`<path d="M0 486C140 452 280 476 420 440C560 404 700 430 840 392C980 354 1120 380 1250 340C1320 318 1370 320 1400 310V${H}H0Z" fill="url(#tzjH3)"/>` +
`<g fill="none" stroke="#8FBE98" stroke-width="1.3" opacity=".5"><path d="M0 512C140 478 280 502 420 466C560 430 700 456 840 418C980 380 1120 406 1250 366C1320 344 1370 346 1400 336"/><path d="M0 538C140 504 280 528 420 492C560 456 700 482 840 444C980 406 1120 432 1250 392C1320 370 1370 372 1400 362"/></g>`;
return { sky, hills };
}
const C = { teal: '#16A39A', mustard: '#EDA72C', indigo: '#5A63CC', orange: '#F0803A', green: '#3FA36C', plum: '#9455B0', rose: '#E0567F' };
const WOOD = { t: '#F6D9A8', l: '#E3B67C', r: '#C89658' };
function basket(x, y, z, cols) {
const [bx, by] = pt(x, y, z);
return `<path d="M${r1(bx - 7.5)} ${r1(by - 4.4)}q0 6.4 7.5 6.4t7.5 -6.4z" fill="${lg('#C89658')}"/><ellipse cx="${r1(bx)}" cy="${r1(by - 4.4)}" rx="7.5" ry="3.3" fill="#8A5A2B"/>` +
`<circle cx="${r1(bx - 3.2)}" cy="${r1(by - 5.8)}" r="3.1" fill="${rg(cols[0])}"/><circle cx="${r1(bx + 2.8)}" cy="${r1(by - 6.1)}" r="3.2" fill="${rg(cols[1])}"/><circle cx="${r1(bx - .2)}" cy="${r1(by - 8.6)}" r="2.9" fill="${rg(cols[2])}"/>`;
}
function d1(add) {                                        // 1 · Join a Self Help Group
add(-9, tree(-1.9, -1.72, 0, { s: 1.04, c: '#4FA870', fruit: '#F6B93B' }));   // a mango tree in fruit
add(-8, bush(.95, -1.85, 0, { c: '#62B878', flower: '#FFD9E6' }));
const mx = -.6, my = -.42;
add(-7, disc(mx, my, 0, 1.3, '#C9573A') + disc(mx, my, 0, 1.17, '#FBEED5') + disc(mx, my, 0, .8, 'none', 'stroke="#E7A04C" stroke-width="1.5" stroke-dasharray="2.2 2.8"') + disc(mx, my, 0, .42, '#F3D9A6'));
add(mx + my + .02, box(mx - .22, my - .16, 0, .4, .3, .07, '#C9573A') + poly(faceZ(mx - .18, mx + .14, my - .13, my + .1, .075), '#FFFDF6'));
const [kx, ky] = pt(mx + .34, my + .2);
add(mx + my + .5, `<ellipse cx="${r1(kx)}" cy="${r1(ky)}" rx="3" ry="1.6" fill="#F2B63D"/><ellipse cx="${r1(kx + 2.6)}" cy="${r1(ky - 2.2)}" rx="3" ry="1.6" fill="#FFE08A"/>`);
[[236, C.teal, 1], [176, C.mustard, 2], [296, C.indigo, 0], [116, C.orange, 1], [56, C.green, 2]].forEach(([a, c, sk]) => {
const x = mx + 1.02 * Math.cos(a * Math.PI / 180), y = my + 1.02 * Math.sin(a * Math.PI / 180);
add(x + y, person(x, y, 0, { c, seated: true, s: .84, skin: SKIN[sk], flip: a > 200 }));
});
add(3.1, bush(-1.3, 1.75, 0, { s: .78, c: '#62B878' }));
add(3.2, tuft(-58, 3) + tuft(4, 30) + tuft(62, -12) + blossom(-22, 24) + blossom(20, 27, '#FFE08A') + blossom(-36, 16));
}
function d2(add) {                                        // 2 · Save and build credit
add(-9, bush(-1.2, -1.75, 0, { s: 1.05, c: '#4FAE77', flower: '#FFD9E6' }));
const [px, py] = pt(-.55, -.8);
add(-1.4, `<ellipse cx="${r1(px + 8)}" cy="${r1(py + 3)}" rx="29" ry="11.5" fill="url(#tzsh)"/>` +
`<ellipse cx="${r1(px)}" cy="${r1(py - 18.5)}" rx="22" ry="19.8" fill="${rg('#D9714A')}"/>` +
`<path d="M${r1(px - 20.4)} ${r1(py - 24.5)}Q${r1(px)} ${r1(py - 14.5)} ${r1(px + 20.4)} ${r1(py - 24.5)}" fill="none" stroke="#FFF1D6" stroke-width="1.9" stroke-dasharray=".1 4.6" stroke-linecap="round"/>` +
`<path d="M${r1(px - 21.6)} ${r1(py - 17.5)}Q${r1(px)} ${r1(py - 7)} ${r1(px + 21.6)} ${r1(py - 17.5)}" fill="none" stroke="#FFF1D6" stroke-width="1.1" opacity=".8"/>` +
`<path d="M${r1(px - 9.6)} ${r1(py - 36)}v-4.8a9.6 4.6 0 0 1 19.2 0v4.8a9.6 4.6 0 0 1 -19.2 0z" fill="${lg('#C9603C')}"/>` +
`<ellipse cx="${r1(px)}" cy="${r1(py - 40.8)}" rx="11" ry="5.1" fill="${lg('#E08A62')}"/><ellipse cx="${r1(px)}" cy="${r1(py - 40.8)}" rx="7.4" ry="3.1" fill="#7A3320"/>`);
add(-1.3, rupeeCoin(r1(px), r1(py - 58), 8.6, 'jr-bob'));
add(-1.76, coinStack(.04, -1.8, 0, 3));
add(-1.12, coinStack(.68, -1.8, 0, 5));
add(-.64, coinStack(1.24, -1.88, 0, 8));
add(-1.2, person(-1.62, .28, 0, { c: C.teal, skin: SKIN[1], hold: '#FFFDF6' }));
const [sx, sy] = pt(1.5, .3);
add(2.1, `<ellipse cx="${r1(sx)}" cy="${r1(sy + 1)}" rx="7.4" ry="3.3" fill="#B98558"/><path d="M${r1(sx)} ${r1(sy)}v-10" stroke="#4E9A58" stroke-width="1.5" stroke-linecap="round"/><path d="M${r1(sx)} ${r1(sy - 8)}q-7.4 -1 -7.8 -7.4q6.9 0 7.8 7.4zM${r1(sx)} ${r1(sy - 10)}q6.4 -1.8 6.4 -7.8q-6.4 .5 -6.4 7.8z" fill="#62B878"/>`);
add(3, millet(.5, 1.7, 0, { s: .9 }) + tuft(-60, 4) + tuft(-8, 31) + blossom(-30, 20) + blossom(30, 22, '#FFE08A'));
}
function d3(add) {                                        // 3 · Choose your business
add(-9, tree(-1.75, -1.15, 0, { s: .9, c: '#F0883C', c2: '#D96A2B' }));
const [sx, sy] = pt(-.35, -.95);
const board = (dy, w, dir, c) => {
const x0 = dir > 0 ? -4.4 : 4.4, x1 = x0 + dir * w, tip = x1 + dir * 7;
const rot = `transform="rotate(${dir * -5} ${r1(sx)} ${r1(sy - dy + 5)})"`;
return `<path d="M${r1(sx + x0)} ${r1(sy - dy)}H${r1(sx + x1)}L${r1(sx + tip)} ${r1(sy - dy + 5)}L${r1(sx + x1)} ${r1(sy - dy + 10)}H${r1(sx + x0)}Z" fill="${lg(c)}" stroke="${mix(c, SHADE, .25)}" stroke-width=".6" stroke-linejoin="round" ${rot}/>` +
`<path d="M${r1(sx + x0 + dir * 4.6)} ${r1(sy - dy + 5)}H${r1(sx + x1 - dir * 2.6)}" stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" opacity=".85" ${rot}/>`;
};
add(-1.3, `<ellipse cx="${r1(sx + 5)}" cy="${r1(sy + 1.5)}" rx="11" ry="4.6" fill="url(#tzsh)"/><path d="M${r1(sx - 2)} ${r1(sy)}V${r1(sy - 66)}Q${r1(sx)} ${r1(sy - 68.4)} ${r1(sx + 2)} ${r1(sy - 66)}V${r1(sy)}Q${r1(sx)} ${r1(sy + 1.7)} ${r1(sx - 2)} ${r1(sy)}Z" fill="${lg('#9C6B40')}"/>` +
board(64, 27, 1, C.teal) + board(50.5, 24, -1, C.mustard) + board(37, 22, 1, '#D8603D'));
add(-1.5, sack(-1.6, .15, 0, '#E3CB9C', 1));
const [hx, hy] = pt(-1.02, .32);
add(-.7, `<ellipse cx="${r1(hx + 2)}" cy="${r1(hy + 1)}" rx="8" ry="3.4" fill="url(#tzsh)"/><ellipse cx="${r1(hx)}" cy="${r1(hy - 2.4)}" rx="6.2" ry="3.2" fill="${lg('#EDB23C')}"/><ellipse cx="${r1(hx)}" cy="${r1(hy - 3.7)}" rx="4.9" ry="2.3" fill="#F7CF6A"/>`);
const [mx, my] = pt(.6, -1.75);
add(-1.15, `<ellipse cx="${r1(mx + 4)}" cy="${r1(my + 1)}" rx="10" ry="4.2" fill="url(#tzsh)"/><path d="M${r1(mx - 6.4)} ${r1(my - 14)}V${r1(my)}a6.4 3.1 0 0 0 12.8 0V${r1(my - 14)}q0 -3.6 -3.1 -5.5v-3.4h-6.6v3.4q-3.1 1.9 -3.1 5.5z" fill="${lg('#C5D2D6')}"/><ellipse cx="${r1(mx)}" cy="${r1(my - 22.9)}" rx="4.2" ry="1.8" fill="#E8EFF0"/><path d="M${r1(mx - 6.4)} ${r1(my - 8.4)}a6.4 3.1 0 0 0 12.8 0" fill="none" stroke="#8FA3A8" stroke-width=".8"/>`);
add(-.55, shadow(1.45, -1.55, 0, .5) + box(1.12, -1.85, 0, .66, .5, .11, C.rose) + box(1.16, -1.81, .11, .58, .44, .11, C.teal) + box(1.2, -1.77, .22, .5, .38, .11, C.mustard));
add(-.1, person(.62, -.72, 0, { c: C.indigo, skin: SKIN[2], hold: '#FFFDF6', flip: true }));
add(3, bush(1.65, .25, 0, { s: .78, flower: '#FFE08A' }) + tuft(-50, 15) + tuft(12, 31) + blossom(-24, 25) + blossom(40, 18, '#FFD9E6'));
}
function d4(add) {                                        // 4 · Learn the skills
add(-9, tree(-1.95, -.75, 0, { s: .74, c: '#3F9C68' }));
const x = -1.75, y = -2.0, w = 1.85, d = 1.12, h = 1.72;
add(-2.2, shadow(x + w / 2 + .3, y + d / 2 + .3, 0, 1.3));
add(-2.1, box(x, y, 0, w, d, h, WALL) +
doorY(x + .72, x + 1.16, y + d, 0, .98) +
winY(x + .16, x + .52, y + d, .5, .96) + winY(x + 1.36, x + 1.7, y + d, .5, .96) +
winX(x + w, y + .32, y + .78, .52, 1.02) +
poly(faceY(x + .14, x + 1.72, y + d, 1.12, 1.5), '#17553F') +
`<text transform="matrix(1 .5 0 1 ${r1(pt(x + .93, y + d, 1.2)[0])} ${r1(pt(x + .93, y + d, 1.2)[1])})" font-family="Inter,Arial,sans-serif" font-size="6.2" font-weight="800" letter-spacing=".7" fill="#FFF6DE" text-anchor="middle">RSETI</text>` +
gableX(x, y, h, w, d, .62, ROOF, .14));
add(-.95, person(1.2, -1.95, 0, { c: C.plum, skin: SKIN[0], s: .95, flip: true }));
const D = '#2F4858';
add(-.8, shadow(.95, -1.3, 0, .62) + box(.5, -1.62, 0, .92, .52, .5, '#B98558') +
box(.62, -1.5, .5, .34, .26, .02, '#FFFDF6') +
box(.56, -1.5, .5, .78, .28, .06, D) + box(1.16, -1.48, .56, .16, .24, .36, D) + box(.64, -1.48, .8, .68, .24, .13, D) + box(.64, -1.46, .66, .13, .2, .14, D) +
`<circle r="2.9" fill="#F6C552" transform="matrix(1 -.5 0 1 ${r1(pt(1.34, -1.36, .76)[0])} ${r1(pt(1.34, -1.36, .76)[1])})"/>`);
add(-.2, person(-1.42, .3, 0, { c: C.orange, skin: SKIN[1], hold: '#3E8FD6' }));
add(3, millet(1.55, .5, 0, { s: .9 }) + tuft(-54, 12) + tuft(-18, 30) + blossom(14, 26) + blossom(-34, 21, '#FFE08A'));
}
function d5(add) {                                        // 5 · Get a loan
add(-9, tree(-1.95, -.75, 0, { s: .74, c: '#55B27A' }));
const x = -1.8, y = -2.0, w = 1.95, d = 1.2, zt = 1.6;
const STONE = { t: '#FFFBF0', l: '#FBF3E2', r: '#E3D2B4' };
let b = shadow(x + w / 2 + .3, y + d / 2 + .3, 0, 1.35);
b += box(x - .1, y, 0, w + .1, d + .26, .09, STONE) + box(x, y, .09, w, d + .12, .09, STONE);          // two steps
b += box(x + .1, y + .1, .18, w - .2, d - .46, 1.25, { t: '#FFF9EC', l: '#F3E4C8', r: '#DCC8A4' });
b += doorY(x + .76, x + 1.2, y + d - .36, .18, 1.08, '#17553F');
[.18, .71, 1.24, 1.77].forEach(dx => { b += cyl(x + dx, y + d - .14, .18, .095, 1.25, '#FFF6E4'); });
b += box(x, y, 1.43, w, d, .17, STONE);
const G = '#2B8766';                                     // roof in the brand green
b += poly([pt(x + w, y, zt), pt(x + w, y + d, zt), pt(x + w / 2, y + d, zt + .7), pt(x + w / 2, y, zt + .7)], mix(G, SHADE, .2));
b += poly([pt(x, y + d, zt), pt(x + w, y + d, zt), pt(x + w / 2, y + d, zt + .7)], '#FFF9EC', 'stroke="#2B8766" stroke-width="1.8" stroke-linejoin="round"');
const [cx, cy] = pt(x + w / 2, y + d, zt + .27);
b += `<g transform="matrix(1 .5 0 1 ${r1(cx)} ${r1(cy)})"><circle r="4" fill="#F6BE3F"/><text y="2.3" font-family="Inter,Arial,sans-serif" font-size="5.8" font-weight="700" fill="#7A4F08" text-anchor="middle">₹</text></g>`;
add(-2.1, b);
const [gx, gy] = pt(.95, -1.72);
add(-.8, `<ellipse cx="${r1(gx + 4)}" cy="${r1(gy + 1)}" rx="12" ry="5" fill="url(#tzsh)"/><path d="M${r1(gx - 8.4)} ${r1(gy)}C${r1(gx - 11.6)} ${r1(gy - 7.4)} ${r1(gx - 8)} ${r1(gy - 14)} ${r1(gx - 3.2)} ${r1(gy - 16.3)}L${r1(gx - 5)} ${r1(gy - 20.4)}Q${r1(gx)} ${r1(gy - 22.8)} ${r1(gx + 5)} ${r1(gy - 20.4)}L${r1(gx + 3.2)} ${r1(gy - 16.3)}C${r1(gx + 8)} ${r1(gy - 14)} ${r1(gx + 11.6)} ${r1(gy - 7.4)} ${r1(gx + 8.4)} ${r1(gy)}Q${r1(gx)} ${r1(gy + 3.2)} ${r1(gx - 8.4)} ${r1(gy)}Z" fill="${lg('#E9B44C')}"/>` +
`<path d="M${r1(gx - 3.8)} ${r1(gy - 16.4)}Q${r1(gx)} ${r1(gy - 14.6)} ${r1(gx + 3.8)} ${r1(gy - 16.4)}" fill="none" stroke="#9A6A12" stroke-width="1.2" stroke-linecap="round"/><text x="${r1(gx)}" y="${r1(gy - 4.2)}" font-family="Inter,Arial,sans-serif" font-size="8.4" font-weight="700" fill="#8A5A0B" text-anchor="middle">₹</text>`);
add(-.5, coinStack(1.42, -1.88, 0, 4));
add(-.3, `<g class="jr-bob"><g transform="translate(${r1(gx + 9)} ${r1(gy - 47)}) rotate(7)"><rect x="-8.4" y="-10.6" width="16.8" height="21.2" rx="2.2" fill="#FFFFFF" stroke="#E3D2B4" stroke-width=".8"/><path d="M-4.6 -6h9.2M-4.6 -2.8h9.2M-4.6 .4h5.4" stroke="#C9B58E" stroke-width="1.1" stroke-linecap="round"/><circle cx="3.3" cy="5.5" r="3.9" fill="#2B8766"/><path d="M1.5 5.6l1.4 1.4 2.5-2.8" fill="none" stroke="#FFFFFF" stroke-width="1.1" stroke-linecap="round" stroke-linejoin="round"/></g></g>`);
add(-.2, person(-1.5, .28, 0, { c: C.teal, skin: SKIN[2], hold: '#FFFDF6' }));
add(3, bush(1.6, .3, 0, { s: .78, flower: '#FFFFFF' }) + tuft(-52, 13) + tuft(14, 31) + blossom(-26, 24, '#FFE08A') + blossom(38, 19));
}
function d6(add) {                                        // 6 · Sell and grow
add(-9, palm(-1.92, -1.3, 0, { s: .9 }));
const x = -1.6, y = -1.95, w = 2.05, d = .8;
const zb = 2.05, zf = 1.58, y0 = y - .2, y1 = y + d + .22, ax0 = x - .2, n = 7, aw = (w + .4) / n;
let st = shadow(x + w / 2 + .4, y + d / 2 + .6, 0, 1.4);
[[x - .08, y - .08], [x + w + .08, y - .08]].forEach(([px, py]) => { st += cyl(px, py, 0, .065, zb, '#9C6B40'); });
st += box(x, y, 0, w, d, .72, WOOD) + poly(faceY(x + .12, x + w - .12, y + d, .1, .6), '#D8A565');
for (let i = 0; i < n; i++) {                            // striped awning with a scalloped edge
const c = i % 2 ? '#FFF6E4' : '#DE6A45';
st += poly([pt(ax0 + aw * i, y0, zb), pt(ax0 + aw * (i + 1), y0, zb), pt(ax0 + aw * (i + 1), y1, zf), pt(ax0 + aw * i, y1, zf)], c, seam(c));
const p = pt(ax0 + aw * i, y1, zf), q = pt(ax0 + aw * (i + 1), y1, zf);
st += `<path d="M${r1(p[0])} ${r1(p[1])}L${r1(q[0])} ${r1(q[1])}V${r1(q[1] + 3.6)}A${r1(aw * S / 2)} ${r1(aw * S / 2.2)} 0 0 1 ${r1(p[0])} ${r1(p[1] + 3.6)}Z" fill="${i % 2 ? '#F1E3C6' : '#C2542F'}"/>`;
}
st += poly([pt(ax0 + w + .4, y0, zb), pt(ax0 + w + .4, y1, zf), pt(ax0 + w + .4, y1, zf - .18), pt(ax0 + w + .4, y0, zb - .18)], '#B94E2B');
[[x - .08, y1 - .08], [x + w + .08, y1 - .08]].forEach(([px, py]) => { st += cyl(px, py, 0, .065, zf, '#9C6B40'); });
add(-2.0, st);
const by = -.52;
const jar = (jx, c) => cyl(jx, by, .28, .12, .32, c) + `<ellipse cx="${r1(pt(jx, by, .6)[0])}" cy="${r1(pt(jx, by, .6)[1])}" rx="3.4" ry="1.7" fill="#7A4A2C"/>`;
add(-1.2, shadow(-.35, by + .2, 0, 1.05, .8) + box(-1.38, by - .2, 0, 1.95, .4, .28, WOOD) +
basket(-1.12, by, .28, ['#E5533D', '#F0883C', '#F6C552']) + basket(-.6, by, .28, ['#62B878', '#8DC36A', '#F6C552']) +
jar(-.16, '#EDB23C') + jar(.12, '#D8603D') +
box(.3, by - .15, .28, .22, .3, .07, C.rose) + box(.31, by - .14, .35, .2, .28, .07, C.indigo) + box(.32, by - .13, .42, .18, .26, .07, C.teal));
const [fx, fy] = pt(1.45, -1.72);
add(-.6, `<ellipse cx="${r1(fx + 4)}" cy="${r1(fy + 1)}" rx="9" ry="3.8" fill="url(#tzsh)"/><path d="M${r1(fx - 1.4)} ${r1(fy)}V${r1(fy - 86)}h2.8V${r1(fy)}Q${r1(fx)} ${r1(fy + 1.4)} ${r1(fx - 1.4)} ${r1(fy)}Z" fill="${lg('#C7B08A')}"/>` +
`<path class="jr-flag" d="M${r1(fx + 1.4)} ${r1(fy - 85)}q10 -4.6 19 1.4q-9 4.6 -19 10z" fill="${lg('#F2B63D')}"/><circle cx="${r1(fx)}" cy="${r1(fy - 88)}" r="2.8" fill="${rg('#F6C552')}"/>` +
sparkle(r1(fx + 22), r1(fy - 96), 4.6, 'jr-tw') + sparkle(r1(fx - 13), r1(fy - 78), 3.2, 'jr-tw jr-tw2') + sparkle(r1(fx + 17), r1(fy - 64), 2.6, 'jr-tw jr-tw3'));
const b0 = pt(x + w + .08, y1 - .08, zf), b1 = [fx, fy - 56], mxb = (b0[0] + b1[0]) / 2, myb = (b0[1] + b1[1]) / 2 + 12;
let bun = `<path d="M${r1(b0[0])} ${r1(b0[1])}Q${r1(mxb)} ${r1(myb)} ${r1(b1[0])} ${r1(b1[1])}" fill="none" stroke="#8A6A46" stroke-width=".8"/>`;
[.2, .4, .6, .8].forEach((t, i) => {
const qx = (1 - t) * (1 - t) * b0[0] + 2 * t * (1 - t) * mxb + t * t * b1[0], qy = (1 - t) * (1 - t) * b0[1] + 2 * t * (1 - t) * myb + t * t * b1[1];
bun += `<path d="M${r1(qx - 3.2)} ${r1(qy - .6)}h6.4l-3.2 6.8z" fill="${[C.teal, '#F6C552', C.rose, C.indigo][i]}"/>`;
});
add(-.55, bun);
add(-.4, person(-1.55, .5, 0, { c: C.orange, skin: SKIN[1], flip: true }));
add(-.3, sack(-2.02, 1.0, 0, '#D9BC88', .8));
add(3, millet(-.2, 1.75, 0, { s: .9 }) + millet(.55, 1.6, 0, { s: .78 }) + tuft(-36, 27) + blossom(36, 20) + blossom(54, 9, '#FFE08A'));
}
const STEPS = [
{ build: d1, you: [50, 12], pathFrom: 'centre', pebbles: [[60, 6], [80, -1]] },
{ build: d2, you: [-22, 17], pebbles: [[-62, 5], [44, 9], [72, 2]] },
{ build: d3, you: [-12, 17], pebbles: [[-46, 8], [56, 7]] },
{ build: d4, you: [-2, 17], pebbles: [[-58, 6], [60, 4]] },
{ build: d5, you: [-8, 17], pebbles: [[-52, 8], [48, 9], [74, 1]] },
{ build: d6, you: [52, 14], pathTo: 'centre', pebbles: [[-58, 6], [-30, 9]] }
];
const TZ = { w: 1440, h: 780, s: 0.96, ox: 48, oy: 232, lab: 182 };
let TILES = null;
const tiles = () => (TILES ||= STEPS.map((st, i) => terrace(i + 1, st)));
function terraceScene() {
const { s, ox, oy, w, h } = TZ;
const T = tiles();
const { sky, hills } = stageBg();
def('mist', `<linearGradient id="ID" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#F8F0DC" stop-opacity="0"/><stop offset=".22" stop-color="#F8F0DC" stop-opacity=".55"/><stop offset=".42" stop-color="#F8F0DC"/></linearGradient>`);
const X = (x) => ox + s * x, Y = (y) => oy + s * y;
const terr = T.map((t) => `<g transform="translate(${t.cx} ${t.yk})"><g class="jr-obj" data-step="${t.k}">${t.inner}</g></g>`).join('');
const mistTop = r1(Y(STAGE.H - 145));
const svg = `<g transform="translate(-320 ${oy}) scale(${r1((w + 640) / STAGE.W * 1000) / 1000} ${s})">${hills}</g>` +
`<g transform="translate(${ox} ${oy}) scale(${s})">${sky}${terr}</g>` +
`<rect x="-400" y="${mistTop}" width="${w + 800}" height="250" fill="url(#tzmist)"/>`;
const stops = T.map((t) => ({ l: X(t.cx - 112), t: Y(t.yk - TZ.lab), w: s * 224, h: s * (TZ.lab + 60) }));
const you = T.map((t) => [X(t.cx + t.you[0]), Y(t.yk + t.you[1])]);
return { svg, stops, you, youW: 62 * s };
}
const youSvg = () => `<svg class="jr-you-svg" viewBox="${YOU_VB.join(' ')}" aria-hidden="true" focusable="false">${youRing()}${youFig()}</svg>`;
const MINI_VB = [-122, -150, 244, 284];
function terraceMini(k) {
const t = tiles()[k - 1];
return `<svg viewBox="${MINI_VB.join(' ')}" aria-hidden="true" focusable="false"><use href="#tzm${k}"/><g class="jr-you-mini"><use href="#tzyou" transform="translate(${t.you[0]} ${t.you[1]}) scale(1.05)"/></g></svg>`;
}
function terraceSprite() {
const minis = tiles().map((t) => `<g id="tzm${t.k}">${isletOf(t)}</g>`).join('');
const fig = `<g id="tzyou">${youFig()}</g>`;
return `<defs>${[...DEFS.values()].join('')}${minis}${fig}</defs>`;
}
function isletArt(build) {
const items = [];
const add = (depth, s) => items.push({ depth, s, i: items.length });
build(add);
const dio = items.sort((a, b) => a.depth - b.depth || a.i - b.i).map((i) => i.s).join('');
def('gTop', `<linearGradient id="ID" gradientUnits="userSpaceOnUse" x1="-70" y1="-46" x2="64" y2="48"><stop offset="0" stop-color="#CFEBAD"/><stop offset="1" stop-color="#98CF84"/></linearGradient>`);
const lip = wallGrad('wLip', '#86C472', '#5FA35D'), s0 = wallGrad('wS0', '#F2CBA2', '#DCAB80'), s1 = wallGrad('wS1', '#EDBB90', '#D49A6E'), s2 = wallGrad('wS2', '#E6AD80', '#CB8B5F');
const wall = band(30, 46, s2) + band(18, 31, s1) + band(8.5, 19, s0) + band(9, 13.5, '#7A4A2C', 'opacity=".2"') + band(0, 9.5, lip);
return `<ellipse cx="8" cy="${HH + 62}" rx="${r1(HW * .86)}" ry="15" fill="url(#tzsh)"/>` + wall +
`<path d="${TOP}" fill="url(#tzgTop)"/><path d="${TOP_IN}" fill="none" stroke="#FFFFFF" stroke-opacity=".42" stroke-width="1.5"/>` +
`<g transform="scale(1.25)">${dio}</g>`;
}
const terraceDefs = () => `<defs>${[...DEFS.values()].join('')}</defs>`;
return {S,pt,P,box,cyl,disc,shadow,poly,faceY,faceX,faceZ,person,tree,palm,bush,millet,tuft,blossom,sack,gableX,doorY,winY,winX,seam,lg,rg,mix,r1,WALL,SKIN,SHADE,C,WOOD,basket,TZ,terraceScene,youSvg,MINI_VB,terraceMini,terraceSprite,isletArt,terraceDefs};})();
M.vignettes=(()=>{
const {S, pt, P, box, cyl, disc, shadow, poly, faceY, faceX, faceZ, person, tree, palm, bush, millet, tuft, blossom, sack, gableX, doorY, winY, winX, seam, lg, rg, mix, r1, WALL, SKIN, SHADE, C, WOOD, basket, isletArt}=M.terraces;
const text = (p, t, size, fill = '#FFF6DE') => `<text transform="matrix(1 .5 0 1 ${r1(p[0])} ${r1(p[1])})" font-family="Inter,Arial,sans-serif" font-size="${size}" font-weight="800" letter-spacing=".6" fill="${fill}" text-anchor="middle">${t}</text>`;
function wheel(x, y, z, r, o = {}) {
const a = pt(x, y - (o.t || .16), z), b = pt(x, y, z), R = r * S;
const w = (p, tyre) => `<g transform="matrix(1 .5 0 1 ${r1(p[0])} ${r1(p[1])})"><circle r="${r1(R)}" fill="${tyre}"/>` + (tyre === '#2A343A' ? `<circle r="${r1(R * .56)}" fill="${o.hub || '#F6C552'}"/><circle r="${r1(R * .2)}" fill="#7A4F08"/>` : '') + '</g>';
return w(a, '#1B2327') + w(b, '#2A343A');
}
function fpo() {
return isletArt(add => {
add(-9, tree(-2.0, -.85, 0, { s: .72, c: '#3F9C68' }));
const x = -1.7, y = -1.95, w = 1.95, d = 1.15, h = 1.6;
add(-2.2, shadow(x + w / 2 + .3, y + d / 2 + .3, 0, 1.35));
add(-2.1, box(x, y, 0, w, d, h, WALL) +
poly(faceY(x + .42, x + 1.5, y + d, 0, 1.02), '#6B4326') + poly(faceY(x + .42, x + 1.5, y + d, .84, 1.02), '#8A5A2B') +
`<ellipse cx="${r1(pt(x + .75, y + d, .16)[0])}" cy="${r1(pt(x + .75, y + d, .16)[1])}" rx="6" ry="4.4" fill="#D9BC88"/><ellipse cx="${r1(pt(x + 1.15, y + d, .2)[0])}" cy="${r1(pt(x + 1.15, y + d, .2)[1])}" rx="6" ry="4.6" fill="#E3CB9C"/><ellipse cx="${r1(pt(x + .95, y + d, .5)[0])}" cy="${r1(pt(x + .95, y + d, .5)[1])}" rx="5.6" ry="4.2" fill="#E9D5AB"/>` +
winX(x + w, y + .3, y + .78, .55, 1.05) +
poly(faceY(x + .32, x + 1.62, y + d, 1.14, 1.48), '#17553F') + text(pt(x + .97, y + d, 1.21), 'FPO', 6.4) +
gableX(x, y, h, w, d, .62, '#DE6A45', .14));
const [wx, wy] = pt(.62, -1.5);
add(-.9, shadow(.72, -1.45, 0, .42) + box(.42, -1.72, 0, .5, .46, .09, '#5F6F68') +
`<path d="M${r1(wx + 9)} ${r1(wy - 2)}v-21" stroke="#5F6F68" stroke-width="2" stroke-linecap="round"/><circle cx="${r1(wx + 9)}" cy="${r1(wy - 26)}" r="5.2" fill="#FFFDF6" stroke="#5F6F68" stroke-width="1.4"/><path d="M${r1(wx + 9)} ${r1(wy - 26)}l2.6 -2.6" stroke="#D8603D" stroke-width="1.2" stroke-linecap="round"/>` +
sack(.6, -1.5, .09, '#E3CB9C', .78));
add(-.5, sack(1.2, -1.95, 0, '#D9BC88', .95) + sack(1.62, -1.6, 0, '#E3CB9C', .95) + sack(1.42, -1.82, .62, '#E9D5AB', .86));
add(-.3, shadow(1.75, -.72, 0, .5) + box(1.42, -.98, 0, .56, .46, .3, WOOD) + basket(1.7, -.75, .3, ['#E5533D', '#F0883C', '#F6C552']));
add(-.1, person(-.2, -.35, 0, { man: true, c: C.indigo, skin: SKIN[1], towel: '#E0567F' }));
add(.2, sack(-.72, .1, 0, '#E3CB9C', .8));
add(-.6, person(-1.55, .45, 0, { c: C.mustard, skin: SKIN[2], hold: '#FFFDF6', flip: true }));
add(3, millet(.3, 1.65, 0, { s: .9 }) + millet(1.0, 1.25, 0, { s: .78 }) + tuft(-44, 20) + tuft(-8, 31) + blossom(-26, 26) + blossom(44, 14, '#FFE08A'));
});
}
function chc() {
return isletArt(add => {
add(-9, palm(-2.0, -1.35, 0, { s: .82 }));
const x = -1.55, y = -2.0, w = 1.75, d = 1.05, h = 1.5;
let sh = shadow(x + w / 2 + .3, y + d / 2 + .3, 0, 1.3);
sh += box(x, y, 0, w, .08, h, { t: '#FFF9EC', l: '#F3E4C8', r: '#DCC8A4' }) + box(x, y, 0, .08, d, h, { t: '#FFF9EC', l: '#F3E4C8', r: '#DCC8A4' });
sh += poly(faceZ(x, x + w, y, y + d, .02), '#D8C9A8');
[[x + .06, y + d - .06], [x + w - .06, y + d - .06], [x + w - .06, y + .06]].forEach(([px, py]) => { sh += cyl(px, py, 0, .06, h, '#9C6B40'); });
sh += box(x + .5, y + .42, 0, .7, .32, .34, '#E9B44C') + `<g transform="matrix(1 .5 0 1 ${r1(pt(x + .72, y + .8, .2)[0])} ${r1(pt(x + .72, y + .8, .2)[1])})"><circle r="4.6" fill="#2A343A"/><circle r="2" fill="#F6C552"/></g>`;
sh += poly(faceY(x + .25, x + 1.5, y + d, 1.12, 1.46), '#17553F') + text(pt(x + .875, y + d, 1.19), 'CHC', 6.2);
sh += gableX(x, y, h, w, d, .58, '#2B8766', .16);
add(-2.1, sh);
const tx = -.05, ty = -.75;
let t = shadow(tx + .2, ty + .55, 0, 1.25, .9);
t += wheel(tx - .95, ty, .26, .26, { hub: '#C7B08A' });                                       // trailer, far wheel
t += box(tx - 1.35, ty + .04, .3, .95, .56, .28, WOOD) + sack(tx - 1.05, ty + .28, .58, '#E3CB9C', .7) + sack(tx - .72, ty + .36, .58, '#D9BC88', .66);
t += wheel(tx - .95, ty + .76, .26, .26, { hub: '#C7B08A' });
t += `<polyline points="${P([pt(tx - .4, ty + .32, .36), pt(tx - .1, ty + .32, .36)])}" stroke="#4A5B54" stroke-width="2" fill="none"/>`;
t += wheel(tx + .1, ty, .5, .5) + wheel(tx + 1.32, ty + .04, .28, .28);                       // far wheels
const R = '#DE5B3A';
t += box(tx - .1, ty + .1, .3, 1.7, .5, .16, '#3C4A50');
t += box(tx + .45, ty + .13, .46, 1.02, .44, .4, R);
t += poly(faceX(tx + 1.47, ty + .18, ty + .52, .52, .8), '#7F2E1A') + `<polyline points="${P([pt(tx + 1.47, ty + .22, .66), pt(tx + 1.47, ty + .48, .66)])}" stroke="#F6C552" stroke-width="1.2" fill="none"/>`;
t += cyl(tx + 1.15, ty + .24, .86, .035, .34, '#3C4A50');
t += box(tx - .12, ty + .1, .46, .62, .5, .7, { t: '#F2F7F4', l: '#E6EFEA', r: '#C5D2CB' }) + winY(tx - .04, tx + .42, ty + .6, .7, 1.08) + winX(tx + .5, ty + .16, ty + .54, .72, 1.08);
t += box(tx - .18, ty + .05, 1.16, .76, .6, .08, R);
t += wheel(tx + .1, ty + .74, .5, .5) + wheel(tx + 1.32, ty + .7, .28, .28);                  // near wheels
add(-1.0, t);
add(.6, person(-1.7, .85, 0, { c: C.teal, skin: SKIN[1], hold: '#FFFDF6' }));
add(2.4, person(1.05, 1.35, 0, { man: true, c: C.green, skin: SKIN[2], towel: '#EDA72C', flip: true }));
add(3, millet(-.5, 1.85, 0, { s: .85 }) + tuft(-58, 8) + tuft(18, 31) + blossom(-26, 27) + blossom(52, 14, '#FFE08A'));
});
}
function cow(x, y) {
const c = { t: '#FFFDF6', l: '#F8F0E0', r: '#DDCDB2' }, br = '#A97447';
let g = shadow(x + .1, y + .1, 0, .7, .9);
[[x - .36, y - .15], [x + .28, y - .15]].forEach(([lx, ly]) => { g += box(lx, ly, 0, .1, .1, .3, c); });
g += `<path d="M${r1(pt(x - .45, y, .62)[0])} ${r1(pt(x - .45, y, .62)[1])}q-5 3 -3.4 10" fill="none" stroke="#DDCDB2" stroke-width="1.5" stroke-linecap="round"/>`;
g += box(x - .45, y - .2, .28, .9, .4, .4, c);
g += poly(faceY(x - .22, x + .12, y + .2, .38, .68), br) + poly(faceZ(x - .36, x - .05, y - .2, y + .2, .685), br) + poly(faceY(x - .45, x - .3, y + .2, .28, .5), br);
[[x - .36, y + .1], [x + .28, y + .1]].forEach(([lx, ly]) => { g += box(lx, ly, 0, .1, .1, .3, c); });
g += box(x + .4, y - .13, .44, .3, .26, .3, c) + box(x + .68, y - .09, .46, .09, .18, .15, '#F1C3B4');
const e = pt(x + .56, y + .13, .64), h = pt(x + .46, y, .74);
g += `<circle cx="${r1(e[0])}" cy="${r1(e[1])}" r="1" fill="#3A241C"/><path d="M${r1(h[0])} ${r1(h[1])}q-3 -4 -1 -7M${r1(h[0] + 6)} ${r1(h[1] - 2.6)}q3 -3 2 -6.6" fill="none" stroke="#C7B08A" stroke-width="1.5" stroke-linecap="round"/>`;
return g;
}
function ifc() {
return isletArt(add => {
let rows = '';
[-2.0, -1.57, -1.14].forEach((y, i) => { rows += poly(faceZ(-.5, 1.6 + i * .16, y, y + .3, .012), i % 2 ? '#C99A66' : '#BF8C58', seam('#C99A66')); });
add(-9, rows);
[[-.3, -1.85], [.3, -1.85], [.9, -1.85], [1.45, -1.85], [0, -1.42], [.6, -1.42], [1.2, -1.42], [-.25, -.99], [.35, -.99], [.95, -.99], [1.55, -.99]].forEach(([x, y]) => add(x + y, millet(x, y, 0, { s: .72 })));
const x = -2.0, y = -1.75, w = 1.15, d = .95, h = 1.0;
add(-2.6, shadow(x + w / 2 + .3, y + d / 2 + .3, 0, .95) + box(x, y, 0, w, d, h, { t: '#FFF4E0', l: '#F6E3C4', r: '#DDC49C' }) + doorY(x + .4, x + .76, y + d, 0, .7, '#8A5A2B') + gableX(x, y, h, w, d, .62, '#E3B45C', .2));
add(-9.5, tree(-1.1, -2.1, 0, { s: .7, c: '#3F9C68' }));
add(-.55, cow(-.5, -.1));
const [px, py] = pt(1.25, .15);
add(1.3, `<ellipse cx="${r1(px)}" cy="${r1(py)}" rx="25" ry="11.6" fill="#8FD0DF" stroke="#E7D3A3" stroke-width="2.6"/><ellipse cx="${r1(px - 4)}" cy="${r1(py - 2)}" rx="13" ry="4.6" fill="#BDE6EE" opacity=".8"/>` +
`<path d="M${r1(px + 8)} ${r1(py + 3)}q4 -3 8 0q-4 3 -8 0zm8 0l3 -2v4z" fill="#F0883C"/>` +
`<path d="M${r1(px + 21)} ${r1(py - 5)}v-11M${r1(px + 24)} ${r1(py - 3)}v-9M${r1(px + 18)} ${r1(py - 6)}v-8" stroke="#4E9A58" stroke-width="1.4" stroke-linecap="round"/>`);
const bed = (bx, by, cols) => box(bx, by, 0, .8, .42, .1, { t: '#A9744A', l: '#C89766', r: '#9A6A3C' }) + cols.map((c, i) => `<circle cx="${r1(pt(bx + .16 + i * .24, by + .21, .1)[0])}" cy="${r1(pt(bx + .16 + i * .24, by + .21, .1)[1] - 2.4)}" r="3.1" fill="${rg(c)}"/>`).join('');
add(.9, bed(-1.95, .62, ['#62B878', '#E5533D', '#62B878']));
add(1.5, bed(-1.6, 1.22, ['#8DC36A', '#F0883C', '#8DC36A']));
add(.3, person(-.95, .75, 0, { c: C.rose, skin: SKIN[0], hold: '#8DC36A', flip: true }));
add(3, tuft(10, 33) + tuft(46, 22) + blossom(-6, 30) + blossom(26, 28, '#FFE08A'));
});
}
const VG_VB = '-124 -150 248 289';
const VG_VB_WIDE = '-128 -132 256 268';
const cache = {};
const fpoArt = () => (cache.fpo ||= fpo());
const chcArt = () => (cache.chc ||= chc());
const ifcArt = () => (cache.ifc ||= ifc());
const vignetteSymbols = () => `<defs><g id="tzvg-fpo">${fpoArt()}</g><g id="tzvg-chc">${chcArt()}</g><g id="tzvg-ifc">${ifcArt()}</g></defs>`;
const vignette = (k, vb = VG_VB_WIDE) => `<svg class="vg" viewBox="${vb}" aria-hidden="true" focusable="false"><use href="#tzvg-${k}"/></svg>`;
return {VG_VB,VG_VB_WIDE,fpoArt,chcArt,ifcArt,vignetteSymbols,vignette};})();
M.stops=(()=>{
const {fpoArt, chcArt, ifcArt, VG_VB}=M.vignettes;
const {f, P, poly, flat, box, cyl, shadow, island, treeRound, treePine, bush, woman, pointer}=M.core;
function hut(c, w, d, h, rh) {
const p = pointer(c, w, d);
let s = box(c, w, d, h, { left: 'url(#gWallL)', right: 'url(#gWallR)' });
s += poly([p(w * 0.56, d, 0), p(w * 0.8, d, 0), p(w * 0.8, d, h * 0.7), p(w * 0.56, d, h * 0.7)], '#7C4C29');
s += poly([p(w * 0.6, d, h * 0.08), p(w * 0.76, d, h * 0.08), p(w * 0.76, d, h * 0.6), p(w * 0.6, d, h * 0.6)], '#5A3519');
s += poly([p(w * 0.12, d, h * 0.34), p(w * 0.38, d, h * 0.34), p(w * 0.38, d, h * 0.7), p(w * 0.12, d, h * 0.7)], '#2F6B53');
s += poly([p(w * 0.12, d, h * 0.34), p(w * 0.38, d, h * 0.34), p(w * 0.38, d, h * 0.42), p(w * 0.12, d, h * 0.42)], '#FFD27A');
s += poly([p(w, d * 0.3, h * 0.36), p(w, d * 0.6, h * 0.36), p(w, d * 0.6, h * 0.68), p(w, d * 0.3, h * 0.68)], '#245744');
const ov = 5;
const R0 = p(-ov, d / 2, h + rh), R1 = p(w + ov, d / 2, h + rh);
s += poly([p(-ov, -ov, h - 3), p(w + ov, -ov, h - 3), R1, R0], 'url(#gRoofB)');
s += poly([p(w, 0, h), p(w, d, h), p(w, d / 2, h + rh)], 'url(#gWallR)');
s += poly([p(-ov, d + ov, h - 3), p(w + ov, d + ov, h - 3), R1, R0], 'url(#gRoofF)');
for (let i = 1; i < 6; i++) { const a = -ov + ((w + 2 * ov) * i) / 6; const A = p(a, d + ov, h - 3), B = p(a, d / 2, h + rh); s += `<line x1="${f(A[0])}" y1="${f(A[1])}" x2="${f(B[0])}" y2="${f(B[1])}" stroke="#B4492C" stroke-width="1.2" opacity=".55"/>`; }
const r1 = p(w + ov, d + ov, h - 3); s += `<line x1="${f(R1[0])}" y1="${f(R1[1])}" x2="${f(r1[0])}" y2="${f(r1[1])}" stroke="#FFC2A6" stroke-width="2" stroke-linecap="round" opacity=".7"/>`;
return s;
}
function coinStack(c, n, rx = 12) {
let s = shadow(c[0] + 3, c[1] + 2, rx + 6, rx / 2 + 3);
for (let i = 0; i < n; i++) s += cyl(c, rx, 4.2, { side: 'url(#gGoldSide)', top: 'url(#gGold)' }, i * 4.6);
const top = c[1] - n * 4.6 + 0.4;
s += `<ellipse cx="${f(c[0])}" cy="${f(top)}" rx="${f(rx * 0.62)}" ry="${f(rx * 0.31)}" fill="none" stroke="#C88A14" stroke-width="1" opacity=".7"/>`;
return s;
}
function pot(cx, cy, s = 1) {
const R = 27 * s, by = cy - 27 * s;
return shadow(cx + 5, cy + 2, 32 * s, 11 * s) +
`<path d="M${f(cx - R * 0.6)},${f(cy - 1)} C${f(cx - R * 1.18)},${f(by + R * 0.55)} ${f(cx - R * 1.12)},${f(by - R * 0.72)} ${f(cx - R * 0.44)},${f(by - R * 0.9)} L${f(cx + R * 0.44)},${f(by - R * 0.9)} C${f(cx + R * 1.12)},${f(by - R * 0.72)} ${f(cx + R * 1.18)},${f(by + R * 0.55)} ${f(cx + R * 0.6)},${f(cy - 1)} Q${f(cx)},${f(cy + 3)} ${f(cx - R * 0.6)},${f(cy - 1)} Z" fill="url(#gPot)"/>` +
`<path d="M${f(cx - R * 1.0)},${f(by + 1)} Q${f(cx)},${f(by + R * 0.44)} ${f(cx + R * 1.0)},${f(by + 1)}" fill="none" stroke="#FCE1C6" stroke-width="2.6" opacity=".8"/>` +
`<path d="M${f(cx - R * 0.94)},${f(by + 8)} Q${f(cx)},${f(by + R * 0.66)} ${f(cx + R * 0.94)},${f(by + 8)}" fill="none" stroke="#FCE1C6" stroke-width="2.4" stroke-dasharray="0.1 6" stroke-linecap="round" opacity=".8"/>` +
cyl([cx, by - R * 0.86], R * 0.5, 6 * s, { side: '#B9502F', top: '#EE9874' }) +
`<ellipse cx="${f(cx)}" cy="${f(by - R * 0.86 - 6 * s)}" rx="${f(R * 0.34)}" ry="${f(R * 0.14)}" fill="#5A2617"/>` +
`<ellipse cx="${f(cx - R * 0.45)}" cy="${f(by - R * 0.3)}" rx="${f(R * 0.18)}" ry="${f(R * 0.36)}" fill="#fff" opacity=".3" transform="rotate(20 ${f(cx - R * 0.45)} ${f(by - R * 0.3)})"/>`;
}
function board(base, v, L, H, fill, edge, lines = '#ffffff') {
const p = (s, k) => [base[0] + v[0] * s, base[1] + v[1] * s - k];
const sh = [p(0, 0), p(L, 0), p(L + 9, H / 2), p(L, H), p(0, H)];
const l1a = p(7, H * 0.62), l1b = p(L - 8, H * 0.62), l2a = p(7, H * 0.34), l2b = p(L * 0.6, H * 0.34);
return flat(sh.map((q) => [q[0] + 1.6, q[1] + 2.6]), edge) + poly(sh, fill) +
`<path d="M${f(l1a[0])},${f(l1a[1])}L${f(l1b[0])},${f(l1b[1])}M${f(l2a[0])},${f(l2a[1])}L${f(l2b[0])},${f(l2b[1])}" stroke="${lines}" stroke-width="2" stroke-linecap="round" opacity=".7"/>`;
}
function book(c, z, cover, spine) {
return box(c, 28, 19, 5.6, { top: cover, left: spine, right: '#F8F0DE' }, z) +
(() => { const p = pointer(c, 28, 19, z); const a = p(28, 4, 2.8), b = p(28, 15, 2.8); return `<line x1="${f(a[0])}" y1="${f(a[1])}" x2="${f(b[0])}" y2="${f(b[1])}" stroke="#D9CBB0" stroke-width="1"/>`; })();
}
function stop1() {
return island(86, 20, { seed: 11 }) + treeRound(42, -30, 0.84) + bush(-70, 6, 0.66) +
hut([-30, -12], 50, 40, 30, 22) +
woman(54, 4, 1.12, 'url(#gSariPlum)', '#FFD06A', '#1F7356', { flip: true }) +
woman(35, 16, 1.16, 'url(#gSariTeal)', '#F4A41E', '#C8553D') +
woman(14, 28, 1.2, 'url(#gSariTerra)', '#FFE2A0', '#1F7356');
}
function stop2() {
const coinDrop = `<g transform="translate(-12,-82) rotate(-18)"><ellipse rx="8" ry="8" fill="url(#gGold)"/><ellipse rx="5.2" ry="5.2" fill="none" stroke="#C88A14" stroke-width="1.1"/></g>` +
`<path d="M-26,-90 l-6,-4 M-24,-78 l-7,0 M0,-92 l5,-5" stroke="#E5900C" stroke-width="2" stroke-linecap="round" opacity=".7"/>`;
return island(86, 20, { seed: 12 }) + bush(52, -18, 0.75) +
box([22, -22], 30, 22, 5, { top: 'url(#gForestT)', left: '#2A8A5E', right: '#1E6B4A' }) +
(() => { const p = pointer([22, -22], 30, 22, 5); return poly([p(6, 0), p(10, 0), p(10, 22), p(6, 22)], '#FFD27A') + poly([p(14, 5), p(26, 5), p(26, 9), p(14, 9)], '#E9F6EE'); })() +
pot(-16, 6, 1.02) + coinDrop + coinStack([34, 12], 4, 12.5) + coinStack([56, 0], 2, 10);
}
function stop3() {
const post = [0, -4];
const top = (z) => [post[0], post[1] - z];
const bulb = `<g transform="translate(0,-122)"><circle r="30" fill="url(#gHalo)" opacity=".8"/>` +
`<path d="M-9,-2 C-9,-14 9,-14 9,-2 C9,4 5,6 4.5,10 L-4.5,10 C-5,6 -9,4 -9,-2 Z" fill="url(#gMangoT)"/>` +
`<rect x="-4.6" y="10" width="9.2" height="6" rx="2" fill="#5F7A6E"/><ellipse cx="-3.2" cy="-6" rx="2.4" ry="3.6" fill="#fff" opacity=".55"/>` +
`<path d="M0,-22 v-7 M15,-15 l5,-5 M-15,-15 l-5,-5 M20,-1 h7 M-20,-1 h-7" stroke="#F4A41E" stroke-width="2.4" stroke-linecap="round"/></g>`;
const clip = `<g transform="translate(40,20) rotate(-9)">` + shadow(2, 1, 14, 4) +
`<rect x="-12" y="-33" width="24" height="33" rx="3.5" fill="url(#gWoodT)"/><rect x="-9.5" y="-28.5" width="19" height="26" rx="1.6" fill="#FFFDF7"/>` +
`<path d="M-6,-22h12M-6,-17h9M-6,-12h12M-6,-7h7" stroke="#9DB3A8" stroke-width="1.6" stroke-linecap="round"/><path d="M-6,-22 l1.5,1.5 l3,-3" fill="none" stroke="#2C8C67" stroke-width="1.4"/>` +
`<rect x="-5" y="-35.5" width="10" height="5" rx="2" fill="#24423A"/></g>`;
return island(86, 20, { seed: 13 }) + bush(-58, -6, 0.72) + treePine(56, -20, 0.8) +
board(top(84), [0.894, -0.447], 46, 13, 'url(#gMangoT)', '#C27A06', '#7A4300') +
board(top(68), [-0.894, -0.447], 40, 12, 'url(#gRiverT)', '#22677A') +
shadow(4, 0, 12, 5) + box(post, 7, 7, 92, { top: 'url(#gWoodT)', left: 'url(#gWoodL)', right: 'url(#gWoodR)' }) +
board(top(52), [0.894, 0.447], 42, 12, 'url(#gSariLeaf)', '#2B7E56') +
bulb + clip;
}
function stop4() {
const c = [-20, -14], w = 60, d = 40, h = 38;
const p = pointer(c, w, d);
let s = island(86, 20, { seed: 14 }) + treeRound(54, -26, 0.78) +
shadow(c[0] + 6, c[1] + 16, 58, 24, 0.8) +
box(c, w, d, h, { left: 'url(#gWallL)', right: 'url(#gWallR)' }) +
box(c, w + 5, d + 5, 6, { top: 'url(#gForestT)', left: '#2E8F62', right: '#1F6B4A' }, h);
s += poly([p(7, d, 12), p(41, d, 12), p(41, d, 31), p(7, d, 31)], 'url(#gWoodL)');
s += poly([p(9, d, 14), p(39, d, 14), p(39, d, 29), p(9, d, 29)], 'url(#gBoard)');
const ch = (a1, k1, a2, k2) => { const A = p(a1, d, k1), B = p(a2, d, k2); return `M${f(A[0])},${f(A[1])}L${f(B[0])},${f(B[1])}`; };
s += `<path d="${ch(12, 25, 22, 25)}${ch(12, 21, 30, 21)}${ch(12, 17, 18, 17)}${ch(26, 17, 34, 25)}" stroke="#fff" stroke-width="1.6" stroke-linecap="round" opacity=".85"/>`;
s += poly([p(w, 13, 0), p(w, 26, 0), p(w, 26, 25), p(w, 13, 25)], '#7C4C29');
s += poly([p(w, 30, 13), p(w, 36, 13), p(w, 36, 24), p(w, 30, 24)], '#245744');
const bc = [34, 16];
s += shadow(bc[0] + 4, bc[1] + 3, 26, 10) + book(bc, 0, '#E8774F', '#C8553D') + book([bc[0] + 1.5, bc[1] - 0.8], 5.6, '#4FA3B8', '#2F7F95') + book([bc[0] - 1, bc[1] - 0.4], 11.2, '#FFC24A', '#E5900C');
s += cyl([bc[0], bc[1]], 7.5, 5, { side: '#1E3A31', top: '#2A4A3F' }, 16.8);
s += box([bc[0], bc[1]], 25, 25, 2.4, { top: 'url(#gInk)', left: '#0F2A21', right: '#0B211A' }, 21.8);
const tc = [bc[0], bc[1] - 24.4];
s += `<path d="M${f(tc[0])},${f(tc[1])} L${f(tc[0] + 15)},${f(tc[1] + 6)} L${f(tc[0] + 15)},${f(tc[1] + 17)}" fill="none" stroke="#F4A41E" stroke-width="1.8" stroke-linecap="round"/><ellipse cx="${f(tc[0] + 15)}" cy="${f(tc[1] + 19.5)}" rx="2.6" ry="3.8" fill="#F4A41E"/>`;
return s;
}
function stop5() {
const c = [-18, -12];
let s = island(86, 20, { seed: 15 }) + treePine(58, -24, 0.78) + bush(-64, -2, 0.62) +
shadow(c[0] + 6, c[1] + 18, 62, 26, 0.8) +
box(c, 70, 50, 6, { top: 'url(#gStoneT)', left: '#E6D7B8', right: '#C9B48D' }) +
box(c, 60, 40, 32, { left: 'url(#gWallL)', right: 'url(#gWallR)' }, 6);
const p = pointer(c, 60, 40, 6);
s += poly([p(3, 40, 0), p(57, 40, 0), p(57, 40, 29), p(3, 40, 29)], '#E5D3AE');
[7, 19, 31, 43].forEach((a) => { s += poly([p(a, 42.5, 0), p(a + 6, 42.5, 0), p(a + 6, 42.5, 32), p(a, 42.5, 32)], '#FFFDF7') + poly([p(a + 4, 42.5, 0), p(a + 6, 42.5, 0), p(a + 6, 42.5, 32), p(a + 4, 42.5, 32)], '#E9DCC2'); });
s += box(c, 66, 46, 7, { top: 'url(#gStoneT)', left: '#F6EEDD', right: '#D8C6A2' }, 38);
const q = pointer(c, 66, 46, 45);
s += poly([q(0, 46, 0), q(33, 46, 19), q(33, 0, 19), q(0, 0, 0)], 'url(#gRiverT)');
s += poly([q(33, 46, 19), q(66, 46, 0), q(66, 0, 0), q(33, 0, 19)], 'url(#gRiverR)');
s += poly([q(0, 46, 0), q(66, 46, 0), q(33, 46, 19)], 'url(#gWallL)');
s += poly([q(10, 46, 3), q(56, 46, 3), q(33, 46, 15)], '#EBDCC0');
s += shadow(40, 18, 20, 6) + `<g transform="translate(38,-8)"><ellipse cx="3.6" cy="0" rx="17" ry="17.5" fill="url(#gGoldSide)"/><ellipse rx="17" ry="17.5" fill="url(#gGold)"/>` +
`<ellipse rx="12.6" ry="13" fill="none" stroke="#C88A14" stroke-width="1.3"/><text x="0" y="1" text-anchor="middle" dominant-baseline="central" font-family="Inter, sans-serif" font-weight="800" font-size="17" fill="#A86E0E">₹</text>` +
`<ellipse cx="-6" cy="-8" rx="3.4" ry="5" fill="#fff" opacity=".45" transform="rotate(30 -6 -8)"/></g>`;
s += coinStack([62, 6], 2, 9.5);
return s;
}
function stop6() {
const c = [-10, -10], w = 64, d = 30;
const p = pointer(c, w, d);
const post = (a, b) => { const g = p(a, b); return box(g, 3.6, 3.6, 62, { left: '#9A6338', right: '#7C4C29', top: '#C98F5A' }); };
let s = island(86, 20, { seed: 16 }) + treeRound(-58, -16, 0.74) +
shadow(c[0] + 6, c[1] + 14, 58, 22, 0.8) + post(1, 1) + post(w - 1, 1) +
box(c, w, d, 22, { top: 'url(#gWoodT)', left: 'url(#gWoodL)', right: 'url(#gWoodR)' });
s += poly([p(0, d, 8), p(w, d, 8), p(w, d, 12), p(0, d, 12)], '#F4A41E');
s += poly([p(0, d, 15), p(w, d, 15), p(w, d, 16.6), p(0, d, 16.6)], '#FFF1D6');
const bask = (a, col) => { const g = p(a, d / 2); let t = cyl(g, 8, 6, { side: 'url(#gJute)', top: '#8E5A2E' }, 22); for (let i = 0; i < 5; i++) { const ang = (i / 5) * Math.PI * 2; t += `<circle cx="${f(g[0] + Math.cos(ang) * 4)}" cy="${f(g[1] - 28 + Math.sin(ang) * 2)}" r="3.2" fill="${col}"/>`; } return t + `<circle cx="${f(g[0])}" cy="${f(g[1] - 30)}" r="3.4" fill="${col}"/><circle cx="${f(g[0] - 1.4)}" cy="${f(g[1] - 31.4)}" r="1.1" fill="#fff" opacity=".5"/>`; };
s += bask(13, '#F4C04A') + bask(32, '#E2553A') + bask(51, '#55B07D');
s += post(1, d - 1) + post(w - 1, d - 1);
const stripes = 7; const a0 = -5, a1 = w + 5;
for (let i = 0; i < stripes; i++) {
const s0 = a0 + ((a1 - a0) * i) / stripes, s1 = a0 + ((a1 - a0) * (i + 1)) / stripes;
const col = i % 2 ? '#FFF6E4' : '#F6AE33', val = i % 2 ? '#EADCC0' : '#E08A0C';
s += poly([p(s0, -5, 66), p(s1, -5, 66), p(s1, d + 9, 55), p(s0, d + 9, 55)], col);
const L = p(s0, d + 9, 55), R = p(s1, d + 9, 55), M = [(L[0] + R[0]) / 2, (L[1] + R[1]) / 2 + 9];
s += `<path d="M${f(L[0])},${f(L[1])} Q${f(M[0])},${f(M[1])} ${f(R[0])},${f(R[1])} Z" fill="${val}"/>`;
}
s += `<g transform="translate(-52,22)">` + shadow(3, 1, 15, 5) + `<path d="M-12,0 C-16,-10 -14,-22 -7,-27 L7,-27 C14,-22 16,-10 12,0 Q0,4 -12,0 Z" fill="url(#gJute)"/>` +
`<path d="M-7,-27 C-4,-31 4,-31 7,-27" fill="#E8C98E"/><ellipse cx="0" cy="-28" rx="7.5" ry="3" fill="#F4C04A"/><circle cx="-2" cy="-29" r="1.4" fill="#FFE29A"/><path d="M-6,-24 h12" stroke="#9C7440" stroke-width="2" stroke-linecap="round"/><ellipse cx="-5" cy="-14" rx="2.4" ry="5" fill="#fff" opacity=".25"/></g>`;
s += `<g transform="translate(50,24)">` + shadow(2, 1, 11, 4) + cyl([0, 0], 7, 9, { side: 'url(#gRoofB)', top: '#E98B65' }) +
`<path d="M0,-9 C0,-18 1,-24 0,-32" stroke="#2B7E56" stroke-width="2.2" fill="none" stroke-linecap="round"/>` +
`<ellipse cx="-6" cy="-22" rx="7" ry="3.6" fill="url(#gSariLeaf)" transform="rotate(-28 -6 -22)"/><ellipse cx="6.5" cy="-28" rx="7" ry="3.6" fill="url(#gSariLeaf)" transform="rotate(26 6.5 -28)"/>` +
`<g transform="translate(16,-46)"><circle r="9" fill="#F4A41E"/><path d="M0,4.5 V-4 M-4,0 L0,-4.5 L4,0" stroke="#0F2A21" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round"/></g></g>`;
return s;
}
function youFigure() {
return `<g transform="scale(1.55)">` + shadow(1, 1, 13, 4.5) +
`<path d="M9,-33 C14,-30 15,-22 13,-14" fill="none" stroke="#9C7440" stroke-width="1.6"/>` +
`<path d="M9.5,-17 C9,-11 10.5,-6 15.5,-6.5 C19.5,-7 20,-12 19,-17 Z" fill="url(#gJute)"/>` +
woman(0, 0, 1, 'url(#gSariMango)', '#1F7356', '#C8553D').replace(/^<g transform="translate\(0,0\) scale\(1\)">/, '<g>') + `</g>`;
}
function boxP(p, a0, b0, z0, wa, db, h, fl) {
const B1 = p(a0 + wa, b0, z0), B2 = p(a0 + wa, b0 + db, z0), B3 = p(a0, b0 + db, z0);
const T0 = p(a0, b0, z0 + h), T1 = p(a0 + wa, b0, z0 + h), T2 = p(a0 + wa, b0 + db, z0 + h), T3 = p(a0, b0 + db, z0 + h);
return (fl.left ? poly([B3, B2, T2, T3], fl.left) : '') + (fl.right ? poly([B2, B1, T1, T2], fl.right) : '') + (fl.top ? poly([T0, T1, T2, T3], fl.top) : '');
}
const wheel = (pt, r, hub = 'url(#gMangoT)') =>
`<g transform="matrix(.894 .447 0 1 ${f(pt[0])} ${f(pt[1])})"><circle cx="2.6" cy="-1.4" r="${r}" fill="#16302A"/><circle r="${r}" fill="#24423A"/><circle r="${f(r * 0.62)}" fill="#3E5F51"/><circle r="${f(r * 0.3)}" fill="${hub}"/><path d="M${f(-r * 0.75)},${f(-r * 0.2)} a${f(r * 0.8)},${f(r * 0.8)} 0 0 1 ${f(r * 0.55)},${f(-r * 0.6)}" stroke="#fff" stroke-width="1.6" fill="none" opacity=".25" stroke-linecap="round"/></g>`;
function sack(x, y, s = 1, tone = 'url(#gJute)') {
return `<g transform="translate(${f(x)},${f(y)}) scale(${s})">` + shadow(2, 1, 13, 4.5) +
`<path d="M-12,0 C-15,-9 -14,-19 -8,-24 L8,-24 C14,-19 15,-9 12,0 Q0,3.6 -12,0 Z" fill="${tone}"/><path d="M-8,-24 C-5,-28 5,-28 8,-24 Z" fill="#E9CC94"/>` +
`<path d="M-6,-21 h12" stroke="#9C7440" stroke-width="2" stroke-linecap="round"/><rect x="-5" y="-15" width="10" height="7" rx="1.5" fill="#FFF6E4" opacity=".85"/><ellipse cx="-6" cy="-12" rx="2.2" ry="4.5" fill="#fff" opacity=".22"/></g>`;
}
function cow(x, y, s = 1) {
return `<g transform="translate(${f(x)},${f(y)}) scale(${s})">` + shadow(0, 2, 26, 6) +
`<rect x="-17" y="-14" width="4.6" height="14" rx="2.2" fill="#D9CDB8"/><rect x="9" y="-14" width="4.6" height="14" rx="2.2" fill="#D9CDB8"/>` +
`<path d="M-22,-30 C-24,-40 -14,-44 0,-43 C14,-44 22,-40 21,-29 C20,-20 14,-16 0,-16 C-14,-16 -21,-20 -22,-30 Z" fill="#FBF6EC"/>` +
`<path d="M-6,-42 C-2,-37 6,-37 8,-42 C6,-35 0,-32 -6,-34 Z" fill="#8E5A3A"/><ellipse cx="12" cy="-26" rx="6" ry="4.5" fill="#8E5A3A"/>` +
`<rect x="-12" y="-16" width="4.6" height="16" rx="2.2" fill="#EFE6D6"/><rect x="14" y="-16" width="4.6" height="16" rx="2.2" fill="#EFE6D6"/>` +
`<path d="M21,-34 C26,-34 27,-28 25,-22" stroke="#D9CDB8" stroke-width="2" fill="none" stroke-linecap="round"/>` +
`<g transform="translate(-26,-36)"><path d="M-4,-8 C-8,-12 -9,-6 -6,-4 M6,-8 C9,-12 11,-7 8,-4" stroke="#C49A5C" stroke-width="2" fill="none" stroke-linecap="round"/><ellipse cx="0" cy="0" rx="9" ry="10" fill="#FBF6EC"/><ellipse cx="0" cy="6" rx="7" ry="5" fill="#F2B5A0"/><circle cx="-3.4" cy="-1" r="1.4" fill="#2A1C17"/><circle cx="3.4" cy="-1" r="1.4" fill="#2A1C17"/></g>` +
`<ellipse cx="-10" cy="-38" rx="6" ry="2.6" fill="#fff" opacity=".7"/></g>`;
}
function stop10() { // Unnathi: interest-free loan repaid over months (calendar + coins + sprout)
let s = island(86, 20, { seed: 20 }) + treePine(-62, -12, 0.7) + bush(60, -18, 0.64);
const c = [-18, -10], p = pointer(c, 50, 6);
s += shadow(c[0] + 6, c[1] + 10, 40, 12, 0.8) + box(c, 50, 6, 58, { top: '#F1E4CA', left: 'url(#gWallL)', right: '#D3BD95' });
s += poly([p(0, 6, 46), p(50, 6, 46), p(50, 6, 58), p(0, 6, 58)], 'url(#gRoofF)');
[[10, 58], [40, 58]].forEach(([a, k]) => { const g = p(a, 6, k); s += `<rect x="${f(g[0] - 1.6)}" y="${f(g[1] - 6)}" width="3.2" height="9" rx="1.6" fill="#5A3519"/>`; });
for (let r = 0; r < 3; r++) for (let k = 0; k < 4; k++) {
const a0 = 5 + k * 11, z0 = 34 - r * 12; const done = r * 4 + k < 7;
s += poly([p(a0, 6, z0), p(a0 + 8, 6, z0), p(a0 + 8, 6, z0 + 8), p(a0, 6, z0 + 8)], done ? '#D3EFDC' : '#F6EEDD');
if (done) { const m = p(a0 + 4, 6, z0 + 4); s += `<path d="M${f(m[0] - 2.6)},${f(m[1])} l1.8,1.8 3.4,-3.6" stroke="#1F7356" stroke-width="1.6" fill="none" stroke-linecap="round"/>`; }
}
s += coinStack([34, 14], 5, 12.5);
s += `<g transform="translate(34,-12)"><path d="M0,0 C0,-8 1,-14 0,-20" stroke="#2B7E56" stroke-width="2.2" fill="none" stroke-linecap="round"/><ellipse cx="-6" cy="-12" rx="7" ry="3.6" fill="url(#gSariLeaf)" transform="rotate(-28 -6 -12)"/><ellipse cx="6.5" cy="-18" rx="7" ry="3.6" fill="url(#gSariLeaf)" transform="rotate(26 6.5 -18)"/></g>`;
s += `<g transform="translate(58,6)"><circle r="10" fill="#fff" stroke="#E5900C" stroke-width="1.6"/><text y="1" text-anchor="middle" dominant-baseline="central" font-family="Inter, sans-serif" font-weight="800" font-size="9" fill="#8A4B00">0%</text></g>`;
s += woman(-46, 24, 1.1, 'url(#gSariTeal)', '#F4A41E', '#C8553D');
return s;
}
const STOPS = [stop1, stop2, stop3, stop4, stop5, stop6, fpoArt, chcArt, ifcArt, stop10];
const VB = { 7: VG_VB, 8: VG_VB, 9: VG_VB };
const STOP_VIEWBOX = '-120 -160 240 280';
function stopSymbols(used) {
const want = (id) => !used || used.has(id);
return STOPS.map((fn, i) => want('st' + (i + 1)) ? `<symbol id="st${i + 1}" viewBox="${VB[i + 1] || STOP_VIEWBOX}">${fn()}</symbol>` : '').join('') +
(want('you') ? `<symbol id="you" viewBox="-30 -96 60 104">${youFigure()}</symbol>` : '');
}
return {stop1,stop2,stop3,stop4,stop5,stop6,youFigure,stop10,STOPS,STOP_VIEWBOX,stopSymbols};})();
M.scenes=(()=>{
const {f, rng, spline, segD, samples, bez, treeRound, treePine, bush, cloud, bird, contours, box, shadow}=M.core;
function ridgeData(seed, { x0 = -260, x1 = 1700, y, amp = 30, step = 160, tilt = 0, jitter = 0.5 }) {
const r = rng(seed); const P = [];
for (let x = x0; x <= x1 + step; x += step) P.push([x, y + (tilt * (x - x0)) / (x1 - x0) + (r() - jitter) * amp * 2]);
const segs = spline(P);
const sm = samples(segs, 24).map((s) => s.p);
const yAt = (x) => { let best = sm[0]; for (const p of sm) if (Math.abs(p[0] - x) < Math.abs(best[0] - x)) best = p; return best[1]; };
return { segs, yAt, d: segD(segs) };
}
const fillDown = (rd, bottom, x1 = 1700, x0 = -260, step = 160) => `${rd.d}L${x1 + step},${bottom}L${x0},${bottom}Z`;
const grainDef = `<filter id="grain" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency=".85" numOctaves="2" stitchTiles="stitch"/><feColorMatrix type="saturate" values="0"/><feComponentTransfer><feFuncA type="table" tableValues="0 .07"/></feComponentTransfer></filter>`;
const SLIDE_DEFS = `<defs>${grainDef}</defs>`;
function layers(seed, list, opts = {}) {
return list.map(([y, amp, col, step], i) => { const rd = ridgeData(seed + i, { x0: -100, x1: 1100, y, amp, step: step || 140, tilt: opts.tilt || 0 }); return `<path d="${fillDown(rd, 1000, 1100, -100, step || 140)}" fill="${col}"/>`; }).join('');
}
function pines(seed, y0, n, col, scale = 1) {
const r = rng(seed); let s = '';
for (let i = 0; i < n; i++) { const x = -20 + r() * 1040, h = (40 + r() * 70) * scale, y = y0 + r() * 40; s += `<path d="M${f(x)},${f(y - h)} L${f(x + h * 0.3)},${f(y)} L${f(x - h * 0.3)},${f(y)}Z" fill="${col}"/>`; }
return s;
}
function slideArt(kind, seed = 1, idSuffix = '') {
const id = (n) => n + kind + seed + idSuffix;
let s = '';
if (kind === 'dawn') {
s += `<defs><linearGradient id="${id('sk')}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#F7CF86"/><stop offset=".65" stop-color="#FCEBC6"/></linearGradient></defs><rect width="1000" height="800" fill="url(#${id('sk')})"/>`;
s += `<circle cx="300" cy="330" r="340" fill="url(#gGlow)"/><circle cx="300" cy="336" r="70" fill="#FFE6A8"/>`;
s += layers(seed * 10, [[420, 30, '#C7DCC9'], [480, 34, '#9EC4AB'], [548, 30, '#6FA58A'], [618, 26, '#3E7E61'], [700, 22, '#1C5540']]);
s += `<rect y="470" width="1000" height="70" fill="#fff" opacity=".18"/><rect y="560" width="1000" height="50" fill="#fff" opacity=".12"/>`;
s += pines(seed + 3, 700, 18, '#123F2F', 0.9);
s += `<g fill="#0E3A2A"><path d="M748,800 C752,700 744,640 730,600 L762,598 C760,640 772,700 782,800Z"/><path d="M742,640 C716,620 690,612 660,612 M760,630 C790,606 820,600 850,604" stroke="#0E3A2A" stroke-width="14" fill="none" stroke-linecap="round"/>` +
[[640, 560, 64], [700, 520, 82], [790, 486, 96], [880, 520, 80], [940, 566, 56], [720, 590, 58], [850, 590, 62], [600, 600, 40]].map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r}"/>`).join('') + `</g>` +
[[700, 500, 30], [800, 462, 36], [880, 500, 26]].map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r}" fill="#1A5440" opacity=".7"/>`).join('');
} else if (kind === 'millet') {
s += `<defs><linearGradient id="${id('sk')}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#F3DDB0"/><stop offset="1" stop-color="#FBF1DC"/></linearGradient></defs><rect width="1000" height="800" fill="url(#${id('sk')})"/>`;
s += `<circle cx="760" cy="250" r="220" fill="url(#gGlow)"/><circle cx="760" cy="250" r="46" fill="#FFF0C4"/>`;
s += layers(seed * 10, [[430, 26, '#E3C792'], [500, 22, '#D2AE6C'], [570, 18, '#BE9450', 120]]);
const r = rng(seed + 9);
for (let i = 0; i < 22; i++) {
const x = -30 + i * 50 + r() * 26, base = 820, top = 470 + r() * 140, bend = (r() - 0.5) * 70;
const hx = x + bend, hy = top;
s += `<path d="M${f(x)},${base} Q${f(x + bend * 0.2)},${f((base + top) / 2)} ${f(hx)},${f(hy + 40)}" stroke="#8A6526" stroke-width="5" fill="none" stroke-linecap="round"/>`;
for (let k = 0; k < 9; k++) { const t = k / 8; s += `<ellipse cx="${f(hx + Math.sin(t * 3) * 6)}" cy="${f(hy + 40 - t * 70)}" rx="${f(11 - t * 5)}" ry="${f(9 - t * 3)}" fill="${k % 2 ? '#C98F2E' : '#DDA645'}"/>`; }
s += `<ellipse cx="${f(hx - 4)}" cy="${f(hy - 6)}" rx="3" ry="9" fill="#FCE3A6" opacity=".55"/>`;
}
} else if (kind === 'river') {
s += `<defs><linearGradient id="${id('sk')}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#D3ECEB"/><stop offset="1" stop-color="#F3FAF7"/></linearGradient></defs><rect width="1000" height="800" fill="url(#${id('sk')})"/>`;
s += layers(seed * 10, [[380, 30, '#B4D8D3'], [440, 28, '#8BC0BA'], [505, 22, '#5C9F98']]);
const bands = ['#A3D4AE', '#8AC79A', '#73B888', '#5FA977', '#4D9868', '#3D875A'];
bands.forEach((c, i) => { const y = 540 + i * 46; s += `<path d="M-50,${y} C200,${y - 30} 450,${y + 26} 700,${y - 10} S950,${y - 30} 1060,${y - 6} L1060,900 L-50,900Z" fill="${c}"/><path d="M-50,${y} C200,${y - 30} 450,${y + 26} 700,${y - 10} S950,${y - 30} 1060,${y - 6}" stroke="#E3F4E8" stroke-width="3" fill="none" opacity=".7"/>`; });
s += `<ellipse cx="300" cy="650" rx="190" ry="44" fill="#C4E8EC"/><path d="M180,642 h90 M320,656 h120 M230,666 h60" stroke="#fff" stroke-width="4" stroke-linecap="round" opacity=".8"/>`;
} else if (kind === 'market') {
s += `<defs><linearGradient id="${id('sk')}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#F7DFCF"/><stop offset="1" stop-color="#EDBFA5"/></linearGradient><pattern id="${id('wv')}" width="36" height="36" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><path d="M0,0 V36 M18,0 V36" stroke="#E4A587" stroke-width="5" opacity=".45"/><path d="M0,9 H36 M0,27 H36" stroke="#F3CDB8" stroke-width="5" opacity=".5"/></pattern></defs>`;
s += `<rect width="1000" height="800" fill="url(#${id('sk')})"/><rect width="1000" height="800" fill="url(#${id('wv')})"/>`;
const flags = ['#F4A41E', '#FFF6E4', '#1F7356', '#C8553D', '#FFD27A', '#2F7F95'];
s += `<path d="M-20,90 Q500,220 1020,90" stroke="#8E4A30" stroke-width="3" fill="none"/>`;
for (let i = 0; i < 16; i++) { const t = (i + 0.5) / 16, x = -20 + 1040 * t, y = 90 + 4 * 130 * t * (1 - t) * 0.5 * 2; s += `<path d="M${f(x - 22)},${f(y - 2)} L${f(x + 22)},${f(y - 2)} L${f(x)},${f(y + 44)}Z" fill="${flags[i % 6]}"/>`; }
s += `<rect y="600" width="1000" height="200" fill="#B44A2E"/><rect y="600" width="1000" height="14" fill="#D9663F"/>`;
const basket = (cx, rx, col) => `<ellipse cx="${cx}" cy="600" rx="${rx}" ry="${rx * 0.28}" fill="#7E3A22" opacity=".35"/><path d="M${cx - rx},${600 - rx * 0.5} Q${cx},${600 + rx * 0.5} ${cx + rx},${600 - rx * 0.5} L${cx + rx * 0.8},${600} Q${cx},${600 + rx * 0.2} ${cx - rx * 0.8},600Z" fill="${col}"/><ellipse cx="${cx}" cy="${600 - rx * 0.5}" rx="${rx}" ry="${rx * 0.22}" fill="#F3C266"/>` +
Array.from({ length: 7 }, (_, i) => `<circle cx="${cx - rx * 0.6 + i * rx * 0.2}" cy="${600 - rx * 0.56 - (i % 2) * 8}" r="${rx * 0.12}" fill="${['#E2553A', '#F4C04A', '#55B07D'][i % 3]}"/>`).join('');
s += basket(230, 130, '#C98F5A') + basket(560, 110, '#B97B47') + basket(830, 120, '#D7A26E');
s += `<path d="M380,600 C360,540 372,470 410,440 L450,440 C488,470 500,540 480,600Z" fill="#D9663F"/><ellipse cx="430" cy="440" rx="26" ry="9" fill="#8E3A22"/><path d="M392,520 Q430,540 468,520" stroke="#FCE1C6" stroke-width="5" fill="none" opacity=".8"/>`;
} else if (kind === 'dusk') {
s += `<defs><linearGradient id="${id('sk')}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#173F33"/><stop offset=".45" stop-color="#2F6A50"/><stop offset=".78" stop-color="#E9A443"/></linearGradient></defs><rect width="1000" height="800" fill="url(#${id('sk')})"/>`;
s += `<circle cx="640" cy="560" r="300" fill="url(#gGlow)"/><circle cx="640" cy="566" r="92" fill="#FFD683"/>`;
s += layers(seed * 10, [[560, 26, '#24604A'], [610, 22, '#174536']]);
s += `<rect y="640" width="1000" height="160" fill="#0E3125"/>`;
for (let i = 0; i < 8; i++) s += `<path d="M${-200 + i * 160},800 L${400 + i * 40},640" stroke="#1E4D3B" stroke-width="6"/>`;
s += `<g transform="translate(260,660)" fill="#08221B"><rect x="-10" y="-70" width="150" height="56" rx="10"/><rect x="40" y="-150" width="86" height="86" rx="8" fill="none" stroke="#08221B" stroke-width="12"/><rect x="128" y="-50" width="80" height="34" rx="8"/><circle cx="46" cy="-6" r="56"/><circle cx="188" cy="2" r="32"/><circle cx="46" cy="-6" r="18" fill="#E9A443"/><circle cx="188" cy="2" r="11" fill="#E9A443"/><rect x="180" y="-92" width="9" height="44" rx="3"/></g>`;
}
s += `<use href="#topo-s" width="1000" height="800" style="color:${kind === 'dusk' ? '#FFE3A8' : '#0F2A21'}" opacity="${kind === 'dusk' ? 0.09 : 0.055}"/>`;
s += `<rect class="grain" width="1000" height="800" filter="url(#grain)"/>`;
return `<svg class="art" viewBox="0 0 1000 800" preserveAspectRatio="xMidYMid slice" aria-hidden="true" focusable="false">${s}</svg>`;
}
function portrait(seed = 1, tone = 0) {
const tones = [['#E3F1E6', '#C7E3CF'], ['#FFF1D6', '#F8DDA8'], ['#E2F0F3', '#C3DFE6'], ['#FBE7E0', '#F2C9BA'], ['#EDE9F6', '#D7CFEA']];
const [a, b] = tones[tone % tones.length];
const id = 'pt' + seed;
return `<svg class="art" viewBox="0 0 200 240" preserveAspectRatio="xMidYMid slice" aria-hidden="true" focusable="false"><defs><linearGradient id="${id}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient></defs>` +
`<rect width="200" height="240" fill="url(#${id})"/><use href="#topo-p" width="200" height="240" style="color:#0F2A21" opacity=".07"/>` +
`<circle cx="100" cy="98" r="40" fill="#0F2A21" opacity=".10"/><path d="M22,240 C24,186 58,156 100,156 C142,156 176,186 178,240Z" fill="#0F2A21" opacity=".10"/></svg>`;
}
function hillPattern({ color = '#FFFFFF', opacity = 0.07 } = {}) {
return `<svg class="hills" viewBox="0 0 1440 640" preserveAspectRatio="xMidYMid slice" aria-hidden="true" focusable="false" style="color:${color}"><use href="#topo-wide" width="1440" height="640" opacity="${opacity}"/></svg>`;
}
const TOPO = {
'topo-wide': `<symbol id="topo-wide" viewBox="0 0 1440 640">${contours({ cx: 1180, cy: 224, rings: 19, r0: 34, gap: 34, seed: 4, stroke: 'currentColor', opacity: 1, sw: 1.3, squash: 0.58, n: 18 })}${contours({ cx: 144, cy: 672, rings: 12, r0: 44, gap: 38, seed: 13, stroke: 'currentColor', opacity: 0.8, sw: 1.2, squash: 0.5, n: 18 })}</symbol>`,
'topo-s': `<symbol id="topo-s" viewBox="0 0 1000 800">${contours({ cx: 700, cy: 260, rings: 14, r0: 40, gap: 34, seed: 6, stroke: 'currentColor', opacity: 1, sw: 1.4, n: 18 })}</symbol>`,
'topo-p': `<symbol id="topo-p" viewBox="0 0 200 240">${contours({ cx: 150, cy: 40, rings: 8, r0: 16, gap: 18, seed: 3, stroke: 'currentColor', opacity: 1, sw: 1, n: 16 })}</symbol>`,
};
return {SLIDE_DEFS,slideArt,portrait,hillPattern,TOPO};})();
const I=M.icons,T=M.terraces,V=M.vignettes,St=M.stops,Sc=M.scenes;
return {icon:I.icon,ICONS:I.ICONS,GRADIENTS:M.core.GRADIENTS,TZ:T.TZ,terraceScene:T.terraceScene,terraceMini:T.terraceMini,youSvg:T.youSvg,terraceSprite:T.terraceSprite,terraceDefs:T.terraceDefs,
 vignetteSymbols:V.vignetteSymbols,vignette:V.vignette,stopSymbols:St.stopSymbols,slideArt:Sc.slideArt,portrait:Sc.portrait,hillPattern:Sc.hillPattern,TOPO:Sc.TOPO,SLIDE_DEFS:Sc.SLIDE_DEFS};})();
/* ----- configuration for the public site (content, labels, targets). District facts come from D(), LGD and the registries; nothing here is district-specific
   except PD_DISTRICT_TEXT, which holds clearly labelled sample descriptions until each DRDA writes and approves its own. ----- */
// Published figures per district (analytics.published_figures in the live system). Empty until the DRDA verifies and approves a figure:
// the public site then shows it with its source; until then it shows "—" and "DRDA to confirm". SERP dashboard reference figures are never used here.
export default PDART;
