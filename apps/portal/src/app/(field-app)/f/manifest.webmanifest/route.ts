import { NextResponse } from 'next/server';
import { getTranslations } from 'next-intl/server';

/**
 * Web app manifest of the field app (MOBILE_ARCHITECTURE §1 step A): installable, standalone, scope /f/ only (the staff
 * portal is not part of the installed app). Name in the user's language; icons drawn from the portal's brand mark
 * (public/fa-icons, scripts/gen-fieldapp-icons.mjs; no official logo). Light theme by default (outdoor glare, §6).
 */
export const dynamic = 'force-dynamic';

export async function GET(): Promise<NextResponse> {
  const t = await getTranslations('fieldApp.manifest');
  const body = {
    id: '/f/',
    name: t('name'),
    short_name: t('shortName'),
    description: t('description'),
    start_url: '/f/',
    scope: '/f/',
    display: 'standalone',
    orientation: 'portrait',
    background_color: '#f7f8fa',
    theme_color: '#15803d',
    icons: [
      { src: '/fa-icons/icon-192.png', sizes: '192x192', type: 'image/png', purpose: 'any' },
      { src: '/fa-icons/icon-512.png', sizes: '512x512', type: 'image/png', purpose: 'any' },
      { src: '/fa-icons/icon-maskable-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
      { src: '/fa-icons/icon.svg', sizes: 'any', type: 'image/svg+xml', purpose: 'any' },
    ],
  };
  return new NextResponse(JSON.stringify(body), {
    headers: { 'Content-Type': 'application/manifest+json; charset=utf-8', 'Cache-Control': 'no-cache' },
  });
}
