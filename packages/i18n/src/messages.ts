import en from '../messages/en.json';
import te from '../messages/te.json';
import type { Locale } from './config';

export type Messages = typeof en;

const catalogues: Record<Locale, Messages> = { en, te };

export function getMessages(locale: Locale): Messages {
  return catalogues[locale];
}
