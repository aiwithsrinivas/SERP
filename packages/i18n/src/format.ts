import { intlTag, type Locale } from './config';

/** Indian digit grouping (lakh/crore): 1234567 -> "12,34,567". */
export function formatNumber(value: number, locale: Locale, options: Intl.NumberFormatOptions = {}): string {
  return new Intl.NumberFormat(intlTag[locale], options).format(value);
}

/** Rupees with Indian grouping, no decimals by default (money is stored as numeric(14,2)). */
export function formatRupees(value: number, locale: Locale, fractionDigits = 0): string {
  return new Intl.NumberFormat(intlTag[locale], {
    style: 'currency',
    currency: 'INR',
    minimumFractionDigits: fractionDigits,
    maximumFractionDigits: fractionDigits,
  }).format(value);
}

/** Dates are stored in UTC and shown in IST (CORE_FOUNDATION §9). */
export function formatDate(value: Date | string, locale: Locale): string {
  const date = typeof value === 'string' ? new Date(value) : value;
  return new Intl.DateTimeFormat(intlTag[locale], { dateStyle: 'medium', timeZone: 'Asia/Kolkata' }).format(date);
}
