# tools/demo-data — removable demo data pack

**Sample data for demonstration only.** The project owner asked for dummy data so that every staff-portal module looks
alive for the pilot districts during showcases, and for all of it to be deleted afterwards. This package generates that
pack as two SQL files and applies them. Nothing here is official data (CLAUDE.md principle 7): every name says "Demo" or
"(sample)", every note says "Sample data for demonstration", and there are no person names, phone numbers, Aadhaar or bank
account numbers (OPEN_DECISIONS #10). Decisions: OPEN_DECISIONS #180–#189.

| File | What |
|---|---|
| `src/load.ts`, `src/remove.ts`, `src/generate.ts` | Deterministic generator (seeded PRNG, no network, no clock) |
| `supabase/demo/load.sql` | Loads the pack (generated; do not edit) |
| `supabase/demo/remove.sql` | Removes the pack (generated; do not edit) |
| `apply.mjs` | Runs either file against a Postgres URL from the environment, in one transaction |
| `test/demo-pack.test.ts` | PGlite test: load, portal functions as demo users, idempotent reload, removal and its safety stops |

## What is loaded (per district)

Districts are the LGD codes listed in `supabase/seed/data/districts.json` `public_site` (the two pilots), looked up in
`core.districts` when the SQL runs. Geography is read from `geo.geo_units` at run time: the first four mandals by LGD code
(the first is the local demo APM's mandal) and the first six villages of each. No district or mandal name is in the code or
the SQL. Dates are relative to the day of loading (IST).

**Scope per district** (`tools/demo-data/scope.json`, keyed by LGD code; OPEN_DECISIONS #181): a district listed under
`limited` is one where the DRDA's **real** data is being loaded (today Vizianagaram, LGD 521: aggregate figures, FPOs, IFC
clusters, CHCs, Mandal Samakhyas, FY targets). There the pack writes nothing that could sit beside or compete with real
records: no Zilla or Mandal Samakhya, FPO, FPG, CHC centre, IFC cluster, scheme enablement or target, and no demo row is
linked to a real record (a link that would need a real parent is skipped). Every other district gets the full pack.
**No district gets demo dashboard figures** (`proj.aggregate_reports`): Manyam shows its SERP reference figures, Vizianagaram
its real figures.

| Module | Full scope (Parvathipuram Manyam) | Limited scope (Vizianagaram) |
|---|---|---|
| Institution Registry | 1 Zilla Samakhya, 4 Mandal Samakhyas, 12 VOs, 48 SHGs (member **counts** for 40), 2 FPOs (shareholder counts), 4 FPGs = 71 institutions; 70 federation / promotion links; 15 registrations; a share verified, two SHGs dormant, some profiles incomplete | 12 VOs (no parent link) and 48 SHGs under them = 60 institutions; 48 links; 6 VO registrations |
| Custom Hiring Centres | 2 centres (run by a demo FPO and a demo VO), 10 implements (one not working each), 10 rate cards, 28 hire log entries over the last month (hirer blank or "Sample hirer"), 4 maintenance entries | none |
| Integrated Farming Clusters | 2 clusters linked to the demo FPOs, 6 areas, 24 plan lines for the current quarter, achievements for the months already started (16 in November), 2 LSCs (one operational with 8 service entries) | none |
| Projects | 3 facility projects (`generic.facility_project`) at different stages with 5 units, and 1 women-entrepreneurs pipeline (`ent.women_entrepreneurs`) with 16 enterprises across identified / credit sanctioned / grounded / on hold / dropped, each linked to a demo SHG; 46 events of which **6 are pending review**; late milestones with their delay reason; 27 links (FPO, MS, VO, CHC, IFC, programme, place); owner / reviewer assignments for people who already hold a role in the district (none are created) | the same projects, units, events and assignments, but no programme on the projects; 19 links (demo VO, demo SHGs, places only) |
| Schemes | 6 programmes enabled for the district (only where no row existed; tagged), 14 targets for the current financial year (district and mandal; half verified) | none |
| Produce and buyers | 3 buyers (e-mail `@example.com`, no phone), 4 lots (2 unchecked drafts, 2 checked drafts) with hidden producers, 3 enquiries (enquiry / matched / introduced) with 3 matches. **No lot is published** unless `--with-public` (then one "Sample lot (demo)" per district) | the same; producers and matches are demo SHGs |
| Data Exchange | 1 committed demo batch (SHG register, 6 rows) in the history; its rollback is refused by design | the same |
| Settings | `demo.data.present` = `true`: the portal shows the "Demo data" banner on every page of the district | the same |

State-wide: 3 "Demo commodity — … (sample)" entries, only while the commodity register has no real entry.

Every row: `source_system = 'demo'`, `source_record_id = 'demo:<lgd>:<key>'`, id = a name-based UUID (version 3, MD5) of `serp-demo:<lgd>:<key>`. Legs and
milestones that the project spine writes from the template are tagged the same way. Scheme enablements
(`proj.programme_districts` has no `source_system`) carry `settings.demo_source_record_id`.

## Commands

```sh
pnpm demo:gen     # regenerate supabase/demo/{load,remove}.sql
pnpm demo:check   # fail if the committed files differ from the generator (part of the test suite too)
pnpm --filter @serp/demo-data test
```

### Local dev stack

```sh
SERP_LOCAL_DEMO=1 pnpm dev:local          # fresh local database with the demo users AND the demo pack
SERP_LOCAL_DEMO=1 SERP_LOCAL_DEMO_PUBLIC=1 pnpm dev:local   # ... and one published sample lot per district
```

The pack is loaded only when the local database is (re)built, after the demo users, so project assignments go to `pd1`,
`dpm1`, `apm1`, `pd2`. The e2e suites do not set the variable (demo off by default).

### Hosted database (the lead)

Prerequisites: migration `20261129200000_portal_demo_status.sql` and the regenerated `supabase/seed/00_platform_catalogue.sql`
(setting default `demo.data.present = false`) are applied, and the portal build with the banner is deployed.

```sh
# PowerShell:  $env:SERP_DEMO_DATABASE_URL = '<pooler URL of the postgres user>'
# Git Bash:    export SERP_DEMO_DATABASE_URL='<pooler URL of the postgres user>'
# Optional, to verify the server certificate: SERP_DEMO_DATABASE_CA_FILE=<path to the Supabase CA certificate>
node tools/demo-data/apply.mjs --load --dry-run   # runs everything and rolls back
node tools/demo-data/apply.mjs --load             # [--with-public] publishes one "Sample lot (demo)" per district
node tools/demo-data/apply.mjs --status           # demo rows per table, districts with the banner on
node tools/demo-data/apply.mjs --remove --dry-run
node tools/demo-data/apply.mjs --remove           # [--include-showcase-edits], see below
```

The URL is read from the environment only, never printed, logged or stored. Use the database **owner** (RLS does not apply
to the owner; every trigger still runs: with no session user the guards treat the writes as system writes, and the
project stages move only through accepted events). Each run is **one transaction**: any error rolls everything back.
Both files are idempotent: a second load writes no row and no audit event; a second removal finds nothing.

## Removal safety

`remove.sql` deletes only rows tagged demo, in foreign-key-safe order, then the banner setting and the tagged scheme
enablements (one that real targets now use is kept and only untagged), and finally asserts that no demo row is left in any
table. Audit rows (`audit.*`) are kept as history.

- **Real data that refers to demo data stops the removal; nothing is deleted.** Before deleting, every foreign key in the
  database that points at a row to be deleted is checked (read from `pg_constraint`, so tables added later are covered),
  plus import rows' `target_id`. Example: a real SHG federated to a demo VO, a real project linked to a demo FPO, a real
  lot with a demo producer or a demo commodity. The error lists each table and column; detach them, then run again. We
  chose to stop rather than detach automatically: silently re-pointing real records is a data change nobody reviewed.
- **Rows staff added to a demo record while showing it** (an event or unit on a demo project, a hire entry on a demo
  centre, a registration of a demo SHG, a match on a demo enquiry) are parts of that record. They also stop the removal by
  default (listed in the error); `--include-showcase-edits` deletes them together with their demo record. A link between
  two institutions counts as such a part only when **both** institutions are demo records.
- Accepting or returning a pending demo event, verifying a demo record or editing it keeps it a demo row: it is removed.

## Notes

- The public site caches buyer lots (OPEN_DECISIONS #152): after removing a pack loaded `--with-public`, the "For buyers"
  page can show the sample lot until its cache refreshes.
- Demo rows shown as verified were verified by the loader as a system step (`verified_by` null); OPEN_DECISIONS #187.
- Project and unit codes are generated by the spine (`PRJ-<lgd>-<year>-<n>`), so demo projects take the next free numbers.
