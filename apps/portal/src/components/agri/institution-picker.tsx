'use client';

import { useEffect, useRef, useState } from 'react';
import { useTranslations } from 'next-intl';

export interface InstitutionOption {
  id: string;
  label: string;
}

/**
 * Institution Registry picker for a link role (the CHC manager, a cluster's FPO; DATABASE_DESIGN §4.5.1). A search box
 * narrows a native <select> (keyboard and screen-reader friendly, works on phones); results come from the plain GET
 * /d/{district}/institution-options (never a server action, so a lookup never queues with the save). Which types qualify
 * is configuration; only records the user can see are offered, and the database checks the choice again on save.
 * Posts `name` = the chosen id, or empty = not linked. The current link stays selectable even when it is outside the
 * user's area (it is then shown without its name).
 */
export function InstitutionPicker({ district, role, name, label, hint, current, initial, error }: {
  district: string; role: string; name: string; label: string; hint?: string;
  current: InstitutionOption | null; initial: InstitutionOption[]; error?: string | null;
}) {
  const t = useTranslations('chc.shared.link');
  const id = `f-${name}`;
  const [query, setQuery] = useState('');
  const [options, setOptions] = useState<InstitutionOption[]>(initial);
  const [value, setValue] = useState(current?.id ?? '');
  const [loading, setLoading] = useState(false);
  const latest = useRef('');
  const first = useRef(true);

  useEffect(() => {
    if (first.current) { first.current = false; return; }
    const q = query.trim();
    latest.current = q;
    setLoading(true);
    const timer = setTimeout(() => {
      fetch(`/d/${encodeURIComponent(district)}/institution-options?role=${encodeURIComponent(role)}&q=${encodeURIComponent(q)}`, { cache: 'no-store' })
        .then((r) => (r.ok ? (r.json() as Promise<InstitutionOption[]>) : []))
        .catch(() => [] as InstitutionOption[])
        .then((rows) => {
          if (latest.current === q) {
            setOptions(rows);
            setLoading(false);
          }
        });
    }, 300);
    return () => clearTimeout(timer);
  }, [district, role, query]);

  // The chosen record stays in the list while another search is shown.
  const chosen = value ? (options.find((o) => o.id === value) ?? (current?.id === value ? current : null)) : null;
  const list = chosen && !options.some((o) => o.id === chosen.id) ? [chosen, ...options] : options;
  const describedBy = [hint ? `${id}-hint` : null, `${id}-status`, error ? `${id}-error` : null].filter(Boolean).join(' ');

  return (
    <div className="grid gap-3 rounded-[var(--radius-control)] border border-border-subtle p-3" data-testid={`picker-${name}`}>
      {hint ? <p id={`${id}-hint`} className="text-xs text-muted">{hint}</p> : null}
      <div className="grid gap-4 sm:grid-cols-2">
        <div className="grid gap-1.5">
          <label htmlFor={`${id}-q`} className="text-sm font-medium">{t('search')}</label>
          <input id={`${id}-q`} type="search" className="input" value={query} autoComplete="off" maxLength={100}
            aria-describedby={`${id}-q-hint`} aria-controls={id} onChange={(e) => setQuery(e.target.value)} />
          <p id={`${id}-q-hint`} className="text-xs text-muted">{t('searchHint')}</p>
        </div>
        <div className="grid gap-1.5">
          <label htmlFor={id} className="text-sm font-medium">{label}</label>
          <select id={id} name={name} className="input" value={value} onChange={(e) => setValue(e.target.value)} aria-busy={loading}
            aria-invalid={error ? true : undefined} aria-describedby={describedBy}>
            <option value="">{t('none')}</option>
            {list.map((o) => <option key={o.id} value={o.id}>{o.label}</option>)}
          </select>
          <p id={`${id}-status`} className="text-xs text-muted" role="status" aria-live="polite">
            {loading ? t('searching') : options.length === 0 ? t('noMatch') : t('found', { n: options.length })}
          </p>
          {error ? <p id={`${id}-error`} className="field-error">{error}</p> : null}
        </div>
      </div>
    </div>
  );
}
