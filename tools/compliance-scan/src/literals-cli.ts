import { join } from 'node:path';
import { loadInputs } from '@serp/seed-gen';
import { buildNamePattern, CODE_ROOTS, isScannedSource, repoRoot, scanForLiterals, SKIP_DIRS, walk } from './scan.ts';

/**
 * pnpm lint (second half) — GOVERNMENT_COMPLIANCE §4: flags district and mandal names (from the LGD
 * snapshot) written as literals in application code under apps/, packages/ and modules/.
 */
const { lgd } = loadInputs();
const names = [...lgd.districts.map((d) => d.district_name), ...lgd.mandals.map((m) => m.subdistrict_name)];
const pattern = buildNamePattern(names);
const files = CODE_ROOTS.flatMap((root) => walk(join(repoRoot, root), isScannedSource, SKIP_DIRS));
const findings = scanForLiterals(files, pattern);

console.log(`literal-scan: ${files.length} source files checked against ${names.length} LGD district/mandal names`);
for (const f of findings) console.log(`  ${f.file}:${f.line}  "${f.match}"`);
console.log(findings.length === 0 ? 'literal-scan: PASS' : `literal-scan: FAIL (${findings.length} findings)`);
process.exit(findings.length === 0 ? 0 : 1);
