import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { RECORD_TABS, REGISTRATION_TYPE_LABELS, typeLabel, typePlural, typeShort, type InstRecord, type InstType, type RecordTab } from '@serp/db/institutions';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { CompletenessRing, StatusPill, TrustPill } from '@/components/institutions/chips';
import { RegistrationForm, VerifyButton } from '@/components/institutions/record-actions';
import { formatDay, localName } from '@/lib/names';
import { errorParam, recordTab } from '@/lib/institutions-forms';
import { unmetRules, verifyOptions } from '@/lib/institutions-view';
import {
  getInstitution, institutionHistory, institutionLinks, institutionRegistrations, requireInstitutions, type InstitutionsSession,
} from '@/server/institutions';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('institutions'))('title') };
}

type Q = Record<string, string | string[] | undefined>;

/**
 * The shared record page of every institution type (DATABASE_DESIGN §4.4): header with type, names, status, trust and
 * completeness; tabs Overview · Profile · Registrations · Federation · History (the other tabs wait for their tables).
 * RLS: not visible = 404.
 */
// helpKey: institutions.registry
export default async function InstitutionPage({ params, searchParams }: { params: Promise<{ district: string; id: string }>; searchParams: Promise<Q> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireInstitutions(district);
  const [record, q] = await Promise.all([getInstitution(s.be, district, id), searchParams]);
  if (!record) notFound();
  const ty = s.types.find((x) => x.code === record.type_code);
  if (!ty) notFound();
  return <Record s={s} district={district} record={record} ty={ty} tab={recordTab(q.tab)} q={q} />;
}

async function Record({ s, district, record, ty, tab, q }: {
  s: InstitutionsSession; district: string; record: InstRecord; ty: InstType; tab: RecordTab; q: Q;
}) {
  const [t, tr, locale] = await Promise.all([getTranslations('institutions'), getTranslations(), getLocale()]);
  const root = `/d/${district}/institutions`;
  const base = `${root}/${record.id}`;
  const name = localName(locale, record.name_en, record.name_te);
  const v = verifyOptions(record);
  const refused = errorParam(q.error);
  const done = typeof q.done === 'string' && ['verify', 'unverify', 'saved', 'removed'].includes(q.done) ? q.done : null;
  const place = [localName(locale, record.geo.name_en, record.geo.name_te),
    record.geo.level !== 'mandal' && record.geo.mandal_en ? localName(locale, record.geo.mandal_en, record.geo.mandal_te) : null].filter(Boolean).join(', ');

  return (
    <div className="grid gap-5">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`${root}/list/${ty.code}`} className="link">{t('record.back', { type: typePlural(ty, locale) })}</Link>
      </nav>
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div className="grid gap-1">
          <div className="flex flex-wrap items-center gap-2">
            <span className="badge" title={typeLabel(ty, locale)}>{typeShort(ty, locale)}</span>
            <h1 className="text-2xl font-semibold">{name}</h1>
            <StatusPill status={record.status} label={t(`status.${record.status}`)} />
            <TrustPill level={record.trust_level} label={t(`trust.${record.trust_level === 'verified' ? 'verified' : 'reported'}`)} />
          </div>
          <p className="text-sm text-muted">{[record.official_code, place].filter(Boolean).join(' · ')}</p>
        </div>
        <div className="flex flex-wrap items-center gap-3">
          <CompletenessRing pct={record.profile_completeness} label={t('profileComplete', { pct: record.profile_completeness })} />
          {record.can.update ? <Link href={`${base}/edit`} className="btn btn-ghost">{t('record.edit')}</Link> : null}
          {v.verify ? <VerifyButton district={district} item="institution" id={record.id} institutionId={record.id} action="verify" label={t('record.verify')} /> : null}
          {v.unverify ? <VerifyButton district={district} item="institution" id={record.id} institutionId={record.id} action="unverify" label={t('record.unverify')} /> : null}
        </div>
      </div>
      {q.saved ? <Notice tone="ok">{t('record.saved')}</Notice> : null}
      {done ? <Notice tone="ok">{t(`record.done.${done}`)}</Notice> : null}
      {refused ? <Notice tone="error">{tr(refused)}</Notice> : null}
      {v.ownChange ? <Notice tone="info">{t('record.ownChange')}</Notice> : null}
      <p className="text-sm text-muted" data-testid="trust-line">
        {record.trust_level === 'verified'
          ? (record.verified_by_name ? t('record.verifiedBy', { name: record.verified_by_name, date: formatDay(locale, record.verified_at) })
            : t('record.verifiedNoName', { date: formatDay(locale, record.verified_at) }))
          : t('record.reportedNote')}
      </p>

      <nav aria-label={t('record.tabsLabel')} className="subnav">
        {RECORD_TABS.map((k) => (
          <Link key={k} href={k === 'overview' ? base : `${base}?tab=${k}`} aria-current={tab === k ? 'page' : undefined}>{t(`record.tabs.${k}`)}</Link>
        ))}
      </nav>

      <Suspense fallback={<LoadingBlock />}>
        {tab === 'overview' ? <OverviewTab s={s} district={district} record={record} ty={ty} /> : null}
        {tab === 'profile' ? <ProfileTab record={record} ty={ty} /> : null}
        {tab === 'registrations' ? <RegistrationsTab s={s} district={district} record={record} ty={ty} edit={typeof q.edit === 'string' ? q.edit : null} /> : null}
        {tab === 'federation' ? <FederationTab s={s} district={district} record={record} /> : null}
        {tab === 'history' ? <HistoryTab s={s} district={district} record={record} /> : null}
      </Suspense>
      <p className="text-xs text-muted">{t('record.later')}</p>
    </div>
  );
}

async function OverviewTab({ s, district, record, ty }: { s: InstitutionsSession; district: string; record: InstRecord; ty: InstType }) {
  const [t, locale] = await Promise.all([getTranslations('institutions'), getLocale()]);
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN');
  const children = Object.values(record.children).reduce((a, b) => a + b, 0);
  const count = ty.details_kind === 'shg' ? record.details?.members_count ?? null : ty.details_kind === 'fpo' ? record.fpo?.shareholders_count ?? null : null;
  const asOf = ty.details_kind === 'shg' ? record.details?.members_as_of ?? null : record.fpo?.shareholders_as_of ?? null;
  const unmet = unmetRules(ty, record);
  const shortOf = (code: string) => { const x = s.types.find((y) => y.code === code); return x ? typeShort(x, locale) : code; };
  const tiles: [string, string, string | null][] = [
    ty.details_kind
      ? [ty.details_kind === 'fpo' ? t('record.shareholdersTile') : t('record.membersTile'), count === null ? '—' : fmt.format(count),
        asOf ? t('list.asOf', { date: formatDay(locale, asOf) }) : null]
      : [t('record.memberInstitutionsTile'), fmt.format(children), null],
    [t('record.registrationsTile'), fmt.format(record.registrations), null],
    [t('record.completenessTile'), `${record.profile_completeness}%`, null],
    [t('record.trustTile'), t(`trust.${record.trust_level === 'verified' ? 'verified' : 'reported'}`), null],
  ];
  return (
    <div className="grid gap-4">
      <dl className="kpi-grid">
        {tiles.map(([label, value, note]) => (
          <div key={label} className="card kpi">
            <dt className="text-xs font-semibold uppercase tracking-wide text-muted">{label}</dt>
            <dd className="tabular text-xl font-semibold">{value}{note ? <span className="block text-xs font-normal text-muted">{note}</span> : null}</dd>
          </div>
        ))}
      </dl>
      <div className="inst-grid">
        <section className="card grid content-start gap-3 p-4" aria-labelledby="chain-title">
          <h2 id="chain-title" className="font-semibold">{t('record.chainTitle')}</h2>
          {record.parents.length === 0 ? (
            <p className="text-sm text-muted">{ty.parent_types.length === 0 ? t('record.top') : t('record.noParent')}</p>
          ) : (
            <ul className="grid gap-2">
              {record.parents.map((p) => (
                <li key={p.link_id} className="chain-i">
                  <span className="text-xs text-muted">{t(`federation.kind.${p.link_kind}`)}</span>
                  <span className="badge">{shortOf(p.type_code)}</span>
                  <Link href={`/d/${district}/institutions/${p.id}`} className="link">{localName(locale, p.name_en, p.name_te)}</Link>
                  {p.geo_mismatch ? <span className="pill" data-tone="warn">{t('list.geoMismatch')}</span> : null}
                </li>
              ))}
            </ul>
          )}
          {children > 0 ? (
            <p className="text-sm">{Object.entries(record.children).map(([code, n]) => `${fmt.format(n)} ${shortOf(code)}`).join(' · ')}</p>
          ) : null}
        </section>
        <section className="card grid content-start gap-3 p-4" aria-labelledby="attention-title">
          <h2 id="attention-title" className="font-semibold">{t('record.attentionTitle')}</h2>
          {unmet.length === 0 && record.trust_level === 'verified' && !record.parents.some((p) => p.geo_mismatch) ? (
            <p className="text-sm">{t('record.allGood')}</p>
          ) : (
            <ul className="grid list-disc gap-1 pl-5 text-sm" data-testid="attention">
              {unmet.map((r) => <li key={r}>{t('record.missing', { what: t(`rules.${r}`) })}</li>)}
              {record.parents.some((p) => p.geo_mismatch) ? <li>{t('record.geoFlag')}</li> : null}
              {record.trust_level !== 'verified' ? <li>{t('record.notVerified')}</li> : null}
            </ul>
          )}
        </section>
      </div>
    </div>
  );
}

async function ProfileTab({ record, ty }: { record: InstRecord; ty: InstType }) {
  const [t, locale] = await Promise.all([getTranslations('institutions'), getLocale()]);
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN');
  const none = t('profile.notSet');
  const yn = (b: boolean | null | undefined) => (b === true ? t('yes') : b === false ? t('no') : none);
  const money = (n: number | null | undefined) => (n === null || n === undefined ? none : `₹${fmt.format(n)}`);
  const rows: [string, string][] = [
    [t('profile.nameEn'), record.name_en],
    [t('profile.nameTe'), record.name_te ?? none],
    [t('profile.code'), record.official_code ?? none],
    [t('profile.type'), typeLabel(ty, locale)],
    [t('profile.formedOn'), record.formed_on ? formatDay(locale, record.formed_on) : none],
    [t('profile.status'), t(`status.${record.status}`)],
    [t('profile.place'), `${localName(locale, record.geo.name_en, record.geo.name_te)}${record.geo.level ? ` (${t(`levels.${record.geo.level}`)})` : ''}`],
    [t('profile.mandal'), record.geo.mandal_en ? localName(locale, record.geo.mandal_en, record.geo.mandal_te) : none],
    [t('profile.lgd'), record.geo.lgd_code ?? none],
    [t('profile.source'), record.import_batch_id || record.source_system !== 'portal' ? t('profile.sourceImport', { source: record.source_system }) : t('profile.sourcePortal')],
    [t('profile.lastChange'), `${formatDay(locale, record.updated_at)}${record.updated_by_name ? ` · ${t('profile.by', { name: record.updated_by_name })}` : ''}`],
  ];
  const d = record.details;
  const f = record.fpo;
  const details: [string, string][] = ty.details_kind === 'shg' ? [
    [t('profile.members'), d?.members_count != null ? fmt.format(d.members_count) : none],
    [t('profile.membersAsOf'), d?.members_as_of ? formatDay(locale, d.members_as_of) : none],
    [t('profile.grade'), d?.grade ?? none],
    [t('profile.meeting'), d?.meeting_frequency ? t(`meeting.${d.meeting_frequency}`) : none],
    [t('profile.bankLinked'), yn(d?.bank_linked)],
  ] : ty.details_kind === 'fpo' ? [
    [t('profile.legalForm'), f?.legal_form ? t(`legalForm.${f.legal_form}`) : none],
    [t('profile.shareholders'), f?.shareholders_count != null ? fmt.format(f.shareholders_count) : none],
    [t('profile.women'), f?.women_shareholders_count != null ? fmt.format(f.women_shareholders_count) : none],
    [t('profile.shareholdersAsOf'), f?.shareholders_as_of ? formatDay(locale, f.shareholders_as_of) : none],
    [t('profile.shareCapital'), money(f?.share_capital_inr)],
    [t('profile.commodities'), f && f.commodities.length ? f.commodities.join(', ') : none],
    [t('profile.ceo'), yn(f?.ceo_in_place)],
    [t('profile.turnover'), f?.turnover_inr != null ? `${money(f.turnover_inr)}${f.turnover_fy ? ` (${f.turnover_fy})` : ''}` : none],
  ] : [];
  return (
    <div className="grid gap-4">
      <section className="card grid gap-3 p-4" aria-labelledby="profile-title">
        <h2 id="profile-title" className="font-semibold">{t('profile.title')}</h2>
        <dl className="kv">{rows.map(([k, val]) => <div key={k}><dt>{k}</dt><dd>{val}</dd></div>)}</dl>
      </section>
      {details.length ? (
        <section className="card grid gap-3 p-4" aria-labelledby="details-title">
          <h2 id="details-title" className="font-semibold">{ty.details_kind === 'fpo' ? t('profile.fpoTitle') : t('profile.detailsTitle')}</h2>
          <p className="text-xs text-muted">{t('form.noPersons')}</p>
          <dl className="kv">{details.map(([k, val]) => <div key={k}><dt>{k}</dt><dd>{val}</dd></div>)}</dl>
        </section>
      ) : null}
    </div>
  );
}

async function RegistrationsTab({ s, district, record, ty, edit }: { s: InstitutionsSession; district: string; record: InstRecord; ty: InstType; edit: string | null }) {
  const [t, locale, rows] = await Promise.all([getTranslations('institutions'), getLocale(), institutionRegistrations(s.be, district, record.id)]);
  const labels = Object.fromEntries([...ty.registration_types].map((c) => [c,
    (REGISTRATION_TYPE_LABELS as readonly string[]).includes(c) ? t(`registrationTypes.${c}`) : c]));
  const editing = edit ? rows.find((r) => r.id === edit) ?? null : null;
  const base = `/d/${district}/institutions/${record.id}`;
  return (
    <div className="grid gap-4">
      {rows.length === 0 ? (
        <EmptyState title={ty.registration_types.length === 0 ? t('registrations.notAllowed') : t('registrations.none')} />
      ) : (
        <div className="card table-wrap" tabIndex={0} role="region" aria-label={t('registrations.title')}>
          <table className="data-table" data-testid="registration-table">
            <caption className="sr-only">{t('registrations.title')}</caption>
            <thead>
              <tr>
                <th scope="col">{t('registrations.type')}</th>
                <th scope="col">{t('registrations.authority')}</th>
                <th scope="col">{t('registrations.number')}</th>
                <th scope="col">{t('registrations.registeredOn')}</th>
                <th scope="col">{t('registrations.validUntil')}</th>
                <th scope="col">{t('registrations.compliance')}</th>
                <th scope="col">{t('list.trustCol')}</th>
                <th scope="col"><span className="sr-only">{t('registrations.actions')}</span></th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => (
                <tr key={r.id}>
                  <td className="font-medium">{labels[r.registration_type] ?? r.registration_type}</td>
                  <td>{r.authority ?? '—'}</td>
                  <td className="tabular">{r.number ?? '—'}</td>
                  <td className="whitespace-nowrap">{r.registered_on ? formatDay(locale, r.registered_on) : '—'}</td>
                  <td className="whitespace-nowrap">{r.valid_until ? formatDay(locale, r.valid_until) : '—'}</td>
                  <td><span className="pill" data-tone={r.compliance_status === 'compliant' ? 'ok' : r.compliance_status === 'overdue' ? 'bad' : r.compliance_status === 'due' ? 'warn' : undefined}>{t(`compliance.${r.compliance_status}`)}</span></td>
                  <td>
                    <TrustPill level={r.trust_level} label={t(`trust.${r.trust_level === 'verified' ? 'verified' : 'reported'}`)} />
                    {r.verified_by_name ? <span className="block text-xs text-muted">{t('profile.by', { name: r.verified_by_name })}</span> : null}
                  </td>
                  <td>
                    <div className="flex flex-wrap gap-2">
                      {record.can.update ? <Link href={`${base}?tab=registrations&edit=${r.id}`} className="btn btn-ghost btn-sm"
                        aria-label={t('registrations.editLabel', { type: labels[r.registration_type] ?? r.registration_type })}>{t('registrations.edit')}</Link> : null}
                      {record.can.verify && r.trust_level !== 'verified' && !r.own_last_change
                        ? <VerifyButton district={district} item="registration" id={r.id} institutionId={record.id} action="verify" label={t('registrations.verify')} compact /> : null}
                      {record.can.verify && r.trust_level === 'verified'
                        ? <VerifyButton district={district} item="registration" id={r.id} institutionId={record.id} action="unverify" label={t('registrations.unverify')} compact /> : null}
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {record.can.update && ty.registration_types.length > 0 ? (
        <section className="card grid gap-3 p-4" aria-labelledby="reg-form-title">
          <h2 id="reg-form-title" className="font-semibold">{editing ? t('registrations.editTitle') : t('registrations.add')}</h2>
          <RegistrationForm key={editing?.id ?? 'new'} district={district} institutionId={record.id} types={[...ty.registration_types]}
            typeLabels={labels} item={editing} />
          {editing ? <Link href={`${base}?tab=registrations`} className="link w-fit text-sm">{t('registrations.cancel')}</Link> : null}
        </section>
      ) : null}
    </div>
  );
}

async function FederationTab({ s, district, record }: { s: InstitutionsSession; district: string; record: InstRecord }) {
  const [t, locale, links] = await Promise.all([getTranslations('institutions'), getLocale(), institutionLinks(s.be, district, record.id)]);
  const shortOf = (code: string) => { const x = s.types.find((y) => y.code === code); return x ? typeShort(x, locale) : code; };
  const groups: [string, typeof links][] = [
    [t('federation.parents'), links.filter((l) => l.direction === 'parent' && l.is_current)],
    [t('federation.children'), links.filter((l) => l.direction === 'child' && l.is_current)],
    [t('federation.history'), links.filter((l) => !l.is_current)],
  ];
  return (
    <div className="grid gap-4">
      {groups.map(([title, rows], gi) => (
        <section key={title} className="card" aria-labelledby={`fed-${gi}`}>
          <h2 id={`fed-${gi}`} className="border-b border-border-subtle px-4 py-3 font-semibold">{title}</h2>
          {rows.length === 0 ? <p className="p-4 text-sm text-muted">{t('federation.none')}</p> : (
            <div className="table-wrap" tabIndex={0} role="region" aria-labelledby={`fed-${gi}`}>
              <table className="data-table">
                <thead>
                  <tr>
                    <th scope="col">{t('federation.link')}</th>
                    <th scope="col">{t('list.name')}</th>
                    <th scope="col">{t('list.code')}</th>
                    <th scope="col">{t('federation.period')}</th>
                  </tr>
                </thead>
                <tbody>
                  {rows.map((l) => (
                    <tr key={l.link_id}>
                      <td>{t(`federation.kind.${l.link_kind}`)} <span className="badge">{shortOf(l.other_type)}</span></td>
                      <td>
                        <Link href={`/d/${district}/institutions/${l.other_id}`} className="link">{localName(locale, l.other_name_en, l.other_name_te)}</Link>
                        {l.geo_mismatch && l.is_current ? <span className="pill ml-1" data-tone="warn">{t('list.geoMismatch')}</span> : null}
                      </td>
                      <td className="tabular text-muted">{l.other_code ?? '—'}</td>
                      <td className="whitespace-nowrap">
                        {l.valid_to ? t('federation.until', { from: formatDay(locale, l.valid_from), to: formatDay(locale, l.valid_to) })
                          : t('federation.since', { date: formatDay(locale, l.valid_from) })}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </section>
      ))}
      <p className="text-xs text-muted">{t('federation.sameDistrict')}</p>
    </div>
  );
}

async function HistoryTab({ s, district, record }: { s: InstitutionsSession; district: string; record: InstRecord }) {
  const [t, locale, rows] = await Promise.all([getTranslations('institutions'), getLocale(), institutionHistory(s.be, district, record.id)]);
  const when = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Kolkata' });
  const field = (f: string) => (t.has(`fields.${f}`) ? t(`fields.${f}`) : f);
  return (
    <section className="card" aria-labelledby="history-title">
      <h2 id="history-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('history.title')}</h2>
      {rows.length === 0 ? <div className="p-4"><EmptyState title={t('history.empty')} /></div> : (
        <ol data-testid="history">
          {rows.map((r, i) => (
            <li key={`${r.at}-${i}`} className="grid gap-1 border-b border-border-subtle px-4 py-3 last:border-b-0">
              <p className="text-sm">
                <span className="font-medium">
                  {t(`history.entity.${r.entity}`)}: {r.event === 'edited' && r.fields.length
                    ? t('history.events.editedFields', { fields: r.fields.map(field).join(', ') }) : t(`history.events.${r.event}`)}
                </span>
                <span className="text-muted"> · {r.actor_name ?? t('history.someone')} · <time dateTime={r.at}>{when.format(new Date(r.at))}</time></span>
              </p>
            </li>
          ))}
        </ol>
      )}
    </section>
  );
}
