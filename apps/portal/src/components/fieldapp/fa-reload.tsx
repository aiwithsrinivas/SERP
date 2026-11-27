'use client';

/** "Try again" on the offline page: reloads (the service worker answers from the network when there is signal). */
export function FaReload({ label }: { label: string }) {
  return <button type="button" className="fa-btn fa-btn-primary" onClick={() => window.location.reload()}>{label}</button>;
}
