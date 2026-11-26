import { execFileSync } from 'node:child_process';
import { readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const app = fileURLToPath(new URL('..', import.meta.url));

describe('illustration kit (approved design)', () => {
  it('the committed drawings match the kit (no drift)', () => {
    expect(() => execFileSync(process.execPath, ['scripts/build-art.mjs', '--check'], { cwd: app, stdio: 'pipe' })).not.toThrow();
  });
  it('drawings are self-contained static SVG: no scripts, no external references, no raster images', () => {
    const dir = `${app}public/art/`;
    for (const f of readdirSync(dir)) {
      const svg = readFileSync(dir + f, 'utf8');
      expect(svg.startsWith('<svg xmlns="http://www.w3.org/2000/svg"'), f).toBe(true);
      expect(svg, f).not.toMatch(/<script|on[a-z]+=|href="(?!#)|url\((?!#)|<image/i);
    }
  });
});
