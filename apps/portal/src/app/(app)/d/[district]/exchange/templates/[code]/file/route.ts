import { cookies } from 'next/headers';
import { NextResponse, type NextRequest } from 'next/server';
import { defaultLocale, getMessages, isLocale, localeCookie } from '@serp/i18n';
import { buildXlsx, templateSheets, toCsv } from '@/lib/exchange-file';
import { listTemplates, requireExchange } from '@/server/exchange';

/**
 * Template download (.xlsx or .csv): the header row in the user's language, one clearly marked example row when the
 * dictionary has examples (synthetic, never real data) and, in the xlsx, a second sheet with the column dictionary. Every
 * cell is written as text and escaped against formula injection.
 */
export async function GET(request: NextRequest, { params }: { params: Promise<{ district: string; code: string }> }): Promise<NextResponse> {
  const { district, code } = await params;
  const s = await requireExchange(district);
  const template = (await listTemplates(s.be, district)).find((x) => x.code === code && x.usable);
  if (!template) return new NextResponse('Not found', { status: 404 });
  const stored = (await cookies()).get(localeCookie)?.value;
  const locale = isLocale(stored) ? stored : defaultLocale;
  const m = getMessages(locale).exchange.templateFile;
  const sheets = templateSheets(template.columns, locale, {
    dataSheet: m.dataSheet, columnsSheet: m.columnsSheet, column: m.column, required: m.required, type: m.type, help: m.help, yes: m.yes, no: m.no,
    example: getMessages(locale).exchange.importKit.templateFile.example,
  });
  const base = template.code.replace(/[^a-z0-9]+/g, '-');
  const format = request.nextUrl.searchParams.get('format') === 'csv' ? 'csv' : 'xlsx';
  const headers = { 'Cache-Control': 'private, no-store', 'X-Content-Type-Options': 'nosniff' };
  if (format === 'csv') {
    return new NextResponse(toCsv(sheets[0]!.rows), {
      headers: { ...headers, 'Content-Type': 'text/csv; charset=utf-8', 'Content-Disposition': `attachment; filename="${base}-template.csv"` },
    });
  }
  return new NextResponse(Buffer.from(buildXlsx(sheets)), {
    headers: {
      ...headers,
      'Content-Type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'Content-Disposition': `attachment; filename="${base}-template.xlsx"`,
    },
  });
}
