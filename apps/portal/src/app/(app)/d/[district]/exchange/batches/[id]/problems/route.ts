import { cookies } from 'next/headers';
import { NextResponse, type NextRequest } from 'next/server';
import { uuidSchema } from '@serp/auth';
import { defaultLocale, getMessages, isLocale, localeCookie } from '@serp/i18n';
import { toCsv } from '@/lib/exchange-file';
import { batchRows, listBatches, requireExchange } from '@/server/exchange';

/**
 * Problems of a batch as CSV (rows with errors and conflicts): row number, proposed action, column, problem, matched record,
 * proposed change and the row's cells. Cells come from the uploaded file, so every one is escaped against formula
 * injection (exchange-file toCsv).
 */
export async function GET(_request: NextRequest, { params }: { params: Promise<{ district: string; id: string }> }): Promise<NextResponse> {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) return new NextResponse('Not found', { status: 404 });
  const s = await requireExchange(district);
  const [batch] = await listBatches(s.be, district, id);
  if (!batch) return new NextResponse('Not found', { status: 404 });
  const stored = (await cookies()).get(localeCookie)?.value;
  const locale = isLocale(stored) ? stored : defaultLocale;
  const m = getMessages(locale).exchange;
  const rows = [...await batchRows(s.be, district, id, 'error', 5000), ...await batchRows(s.be, district, id, 'conflict', 5000)]
    .sort((a, b) => a.row_no - b.row_no);
  const kit = m.importKit.rowErrors as Record<string, string>;
  const problem = (code: string) => (m.rowErrors as Record<string, string>)[code] ?? kit[code] ?? code;
  const out: (string | number | null)[][] = [[m.problems.row, m.problems.action, m.problems.column, m.problems.problem, m.problems.record,
    m.problems.change, ...batch.headers]];
  for (const r of rows) {
    const cells = batch.headers.map((h) => (typeof r.raw[h] === 'string' ? (r.raw[h] as string) : ''));
    const action = (m.review.counts as Record<string, string>)[r.action ?? ''] ?? r.action ?? '';
    if (r.errors.length > 0) {
      for (const e of r.errors) out.push([r.row_no, action, e.column, problem(e.code), r.match_label, null, ...cells]);
    } else {
      const change = r.changes.map((c) => `${c.field}: ${c.from ?? m.review.empty} -> ${c.to}`).join('; ');
      out.push([r.row_no, action, null, r.match_kind === 'ambiguous' ? m.review.match.ambiguous : null, r.match_label, change, ...cells]);
    }
  }
  const name = batch.file_name.replace(/\.[^.]+$/, '').replace(/[^A-Za-z0-9_-]+/g, '-').slice(0, 60) || 'batch';
  return new NextResponse(toCsv(out), {
    headers: {
      'Content-Type': 'text/csv; charset=utf-8',
      'Content-Disposition': `attachment; filename="${name}-problems.csv"`,
      'Cache-Control': 'private, no-store',
      'X-Content-Type-Options': 'nosniff',
    },
  });
}
