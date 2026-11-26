'use client';

import { useRef, useState } from 'react';
import { useTranslations } from 'next-intl';

export interface PlaceOption {
  id: string;
  name: string;
}

/**
 * LGD place picker: a mandal, then (optionally) one of its villages, loaded for the chosen mandal. Posts `mandalId` and
 * `villageId`; the server takes the village when given, else the mandal. Only places the user's scope reaches are offered.
 */
export function PlacePicker({ district, mandals, mandalId, villageId, villages, mandalLabel, villageLabel, required, mandalError, villageError }: {
  district: string; mandals: PlaceOption[]; mandalId: string | null; villageId: string | null; villages: PlaceOption[];
  mandalLabel: string; villageLabel: string; required?: boolean; mandalError?: string | null; villageError?: string | null;
}) {
  const t = useTranslations('chc.shared.place');
  const [mandal, setMandal] = useState(mandalId ?? '');
  const [list, setList] = useState<PlaceOption[]>(villages);
  const [village, setVillage] = useState(villageId ?? '');
  const [loading, setLoading] = useState(false);
  const latest = useRef('');
  // A plain GET (route handler), not a server action: it never queues behind or in front of the form's save.
  const change = (next: string) => {
    setMandal(next);
    setVillage('');
    setList([]);
    latest.current = next;
    if (!next) {
      setLoading(false);
      return;
    }
    setLoading(true);
    fetch(`/d/${encodeURIComponent(district)}/places?mandal=${encodeURIComponent(next)}`, { cache: 'no-store' })
      .then((r) => (r.ok ? (r.json() as Promise<PlaceOption[]>) : []))
      .catch(() => [] as PlaceOption[])
      .then((rows) => {
        if (latest.current === next) {
          setList(rows);
          setLoading(false);
        }
      });
  };
  return (
    <div className="grid gap-4 sm:grid-cols-2">
      <div className="grid gap-1.5">
        <span className="flex gap-1 text-sm font-medium">
          <label htmlFor="f-mandalId">{mandalLabel}</label>
          {required ? <span aria-hidden="true" className="text-muted">*</span> : null}
        </span>
        <select id="f-mandalId" name="mandalId" className="input" value={mandal} onChange={(e) => change(e.target.value)} required={required}
          aria-invalid={mandalError ? true : undefined} aria-describedby={mandalError ? 'f-mandalId-error' : undefined}>
          <option value="">—</option>
          {mandals.map((m) => <option key={m.id} value={m.id}>{m.name}</option>)}
        </select>
        {mandalError ? <p id="f-mandalId-error" className="field-error">{mandalError}</p> : null}
      </div>
      <div className="grid gap-1.5">
        <label htmlFor="f-villageId" className="text-sm font-medium">{villageLabel}</label>
        <select id="f-villageId" name="villageId" className="input" value={village} onChange={(e) => setVillage(e.target.value)}
          disabled={!mandal || loading} aria-busy={loading} aria-invalid={villageError ? true : undefined}
          aria-describedby={villageError ? 'f-villageId-error' : undefined}>
          <option value="">{t('noVillage')}</option>
          {list.map((v) => <option key={v.id} value={v.id}>{v.name}</option>)}
        </select>
        {loading ? <p className="text-xs text-muted" role="status">{t('loading')}</p> : null}
        {villageError ? <p id="f-villageId-error" className="field-error">{villageError}</p> : null}
      </div>
    </div>
  );
}
