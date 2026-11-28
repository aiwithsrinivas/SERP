import { cookies } from 'next/headers';
import { NextResponse, type NextRequest } from 'next/server';
import { RpcError } from '@serp/db';
import { defaultLocale, getMessages, isLocale, localeCookie } from '@serp/i18n';
import { auditCsv, auditFilterSchema, exportFileName, todayIst, withDefaults } from '@/lib/audit-view';
import { auditExport, requireAudit } from '@/server/audit';

/**
 * CSV export of the Audit explorer's filtered events (DATABASE_DESIGN §11.1). The database caps the rows
 * (audit.export.max_rows), masks sensitive values and writes the export to the audit log; every cell is escaped against
 * formula injection (exchange-file toCsv). GET with the same query string as the explorer; never cached.
 */
export async function GET(request: NextRequest, { params }: { params: Promise<{ district: string }> }): Promise<NextResponse> {
  const { district } = await params;
  const s = await requireAudit(district);
  const parsed = auditFilterSchema.safeParse(Object.fromEntries(request.nextUrl.searchParams.entries()));
  if (!parsed.success) return new NextResponse('Bad request', { status: 400 });
  const filter = withDefaults(parsed.data, todayIst());
  let rows;
  try {
    rows = await auditExport(s.be, district, filter);
  } catch (error) {
    const status = error instanceof RpcError && error.code === '42501' ? 403 : error instanceof RpcError && error.code === '22023' ? 400 : 503;
    return new NextResponse(status === 403 ? 'Forbidden' : status === 400 ? 'Bad request' : 'Unavailable', { status });
  }
  const stored = (await cookies()).get(localeCookie)?.value;
  const m = getMessages(isLocale(stored) ? stored : defaultLocale).audit;
  const actions = m.actions as Record<string, string>;
  const c = m.csv;
  const csv = auditCsv(rows, {
    header: [c.at, c.district, c.actor, c.roles, c.actionCode, c.action, c.type, c.record, c.fields, c.before, c.after, c.request],
    action: (code) => actions[code] ?? code,
    actor: (ev) => (ev.actor_user_id === null ? m.actorSystem : ev.actor_name ?? m.actorHidden),
  });
  return new NextResponse(csv, {
    headers: {
      'Content-Type': 'text/csv; charset=utf-8',
      'Content-Disposition': `attachment; filename="${exportFileName(district, filter.from, filter.to, filter.all === '1')}"`,
      'Cache-Control': 'private, no-store',
      'X-Content-Type-Options': 'nosniff',
    },
  });
}
