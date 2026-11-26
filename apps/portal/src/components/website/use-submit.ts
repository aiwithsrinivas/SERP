'use client';

import { startTransition, type FormEvent } from 'react';

/**
 * Submits a form to a useActionState action WITHOUT React's automatic form reset, so a validation error never throws
 * away what the user typed. The clicked button's name/value (intent) is kept via the submitter.
 */
export function submitWithoutReset(action: (fd: FormData) => void) {
  return (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    const submitter = (e.nativeEvent as SubmitEvent).submitter;
    const fd = new FormData(e.currentTarget, submitter instanceof HTMLElement ? submitter : null);
    startTransition(() => action(fd));
  };
}
