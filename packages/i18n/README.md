# @serp/i18n

Telugu + English for every interface string (CLAUDE.md). Telugu is the default locale (OPEN_DECISIONS #7);
a district's own default comes from `core.districts.default_locale`.

| Export | What |
|---|---|
| `locales`, `defaultLocale`, `isLocale`, `localeCookie` | Locale configuration used by both apps (portal: cookie; public site: URL prefix) |
| `getMessages(locale)` | The catalogue in `messages/{te,en}.json`, used by next-intl |
| `formatNumber`, `formatRupees`, `formatDate` | Indian grouping (12,34,567), rupees, dates shown in IST |

The Telugu strings are a working translation **pending native-speaker review** by SERP / the DRDAs (same rule as
the public site, OPEN_DECISIONS assumption 21). District-specific overrides will come from `config.translations`.

`pnpm --filter @serp/i18n test` checks that both catalogues have the same keys, nothing is empty, and the formatters.
