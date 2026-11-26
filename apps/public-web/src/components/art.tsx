/**
 * Drawings of the approved illustration kit as static, cacheable SVG files (public/art, built by scripts/build-art.mjs).
 * Decorative: empty alt text and hidden from assistive technology. Not stock images and not photographs: drawn scenes
 * mark where the district's approved photos go (DESIGN_DIRECTION §4.5).
 */
export type ArtName =
  | `st${1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10}`
  | `vg-${'fpo' | 'chc' | 'ifc'}`
  | `slide-${'dawn' | 'market' | 'river' | 'dusk' | 'millet'}`
  | `portrait-${1 | 2 | 3 | 4 | 5}`
  | `hills-${'light' | 'dark'}`
  | 'terraces'
  | 'you'
  | `terrace-mini-${1 | 2 | 3 | 4 | 5 | 6}`;

/** Intrinsic sizes (viewBox) so the browser reserves space before the file loads (CLS < 0.1). */
const SIZE: Record<string, [number, number]> = {
  st: [240, 280], vg: [256, 268], slide: [1000, 800], portrait: [200, 240], hills: [1440, 640],
  terraces: [1440, 780], you: [60, 104], 'terrace-mini': [244, 284],
};

function sizeOf(name: ArtName): [number, number] {
  if (name.startsWith('terrace-mini')) return SIZE['terrace-mini'] as [number, number];
  const key = name.startsWith('st') ? 'st' : name.split('-')[0] ?? name;
  return SIZE[key] ?? [100, 100];
}

export function Art({ name, className, eager = false }: { name: ArtName; className?: string; eager?: boolean }) {
  const [w, h] = sizeOf(name);
  return (
    // Static SVG drawings: next/image would add nothing for vector art.
    <img
      className={className}
      src={`/art/${name}.svg`}
      width={w}
      height={h}
      alt=""
      aria-hidden="true"
      loading={eager ? 'eager' : 'lazy'}
      decoding="async"
      draggable={false}
    />
  );
}
