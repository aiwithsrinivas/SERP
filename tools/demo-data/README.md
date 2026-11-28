# tools/demo-data — removable demo data pack

**Sample data for demonstration only.** The project owner asked for dummy data so that every staff-portal module looks
alive for the pilot districts during showcases, and for all of it to be deleted afterwards. This package generates that
pack as two SQL files and applies them. Nothing here is official data (CLAUDE.md principle 7): every name says "Demo" or
"(sample)", every note says "Sample data for demonstration", and there are no person names, phone numbers, Aadhaar or bank
account numbers (OPEN_DECISIONS #10). Decisions: OPEN_DECISIONS #180–#189 (Wave 1–2 modules) and #410–#419 (Wave 3
modules: tasks, field visits and reports, the sync log, the second import batch, products).

| File | What |
|---|---|
| `src/load.ts`, `src/wave3.ts`, `src/block.ts`, `src/remove.ts`, `src/generate.ts` | Deterministic generator (seeded PRNG, no network, no clock); `wave3.ts` = tasks, field, sync log, second batch, products |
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
| Projects | 3 facility projects (`generic.facility_project`) at different stages with 5 units, and 1 women-entrepreneurs pipeline (`ent.women_entrepreneurs`) with 16 enterprises across identified / credit sanctioned / grounded / on hold / dropped, each linked to a demo SHG; 46 events of which **6 are pending review**; late milestones with their delay reason; 27 links (FPO, MS, VO, CHC, IFC, programme, place); **no owner / reviewer assignment** by default (#186; with `SERP_LOCAL_DEMO_ASSIGN=1`: people who already hold a role in the district, none created) | the same projects, units, events and assignments, but no programme on the projects; 19 links (demo VO, demo SHGs, places only) |
| Schemes | 6 programmes enabled for the district (only where no row existed; tagged), 14 targets for the current financial year (district and mandal; half verified) | none |
| Produce and buyers | 3 buyers (e-mail `@example.com`, no phone), 4 lots (2 unchecked drafts, 2 checked drafts) with hidden producers, 3 enquiries (enquiry / matched / introduced) with 3 matches. **No lot is published** unless `--with-public` (then one "Sample lot (demo)" per district) | the same; producers and matches are demo SHGs |
| Data Exchange | 2 committed demo batches in the history: SHG register (6 rows) and **women entrepreneurs** (Wave 3 template `proj.women_entrepreneur`, 5 rows on demo enterprise units); their rollback is refused by design | the same (the enterprise units are demo rows) |
| Tasks | 16 manual tasks (open, in progress, blocked, done, cancelled; 2–3 overdue, 3 due today, 5 more due this week, 1 waiting for another), 2 linked to demo projects, 3 form tasks of the sample forms (one closed by its sample report), all **owned by a permission group, no person** (#411); 9 reminders already sent (in-app, to the group), 4 escalations **without a target** (shown on the cards and in the history, in nobody's inbox); no watcher, no acknowledgement; loaded **inactive**, so the daily job ignores them (#418); 2 **"Demo template (sample)"** templates, **disabled** (#412). Only with `SERP_LOCAL_DEMO_ASSIGN=1` (local) / the tests: person owners, 4 watchers, escalation targets with one acknowledgement, and 1 milestone task | the same |
| Field visits and reports | 8 visits to demo SHGs of the first mandal (consent recorded on some, **no GPS point**: `geo.geo_units` keeps no centroid), 7 reports on *Field visit note (sample)* (a draft, one sent and waiting for review, one returned with a reason, one corrected and sent again as version 2, three accepted) and 1 draft *IFC cluster monthly summary (sample)* about the first demo cluster that pulls in the 3 accepted reports of last month (figures summed); **no evidence file** | the same, but the IFC summary is about the first mandal (there is no demo cluster) |
| Device sync log | 11 entries over the last three days from three phones (applied, duplicate, conflict, rejected); one phone last synced longer ago than `field.sync.stale_hours` | the same |
| Products | 8 **"Demo product — … (sample)"** drafts, one per configured category (`public_site.product_categories`, read at run time), a price on 5, two linked to demo SHGs; **none published** unless `--with-public` (then the first two, with the producer consent recorded as a demo record) | **none** (the DRDA's real product drafts are there) |
| Settings | `demo.data.present` = `true`: the portal shows the "Demo data" banner on every page of the district | the same |

State-wide: 3 "Demo commodity — … (sample)" entries, only while the commodity register has no real entry.

**People (#411).** Owner decision 28-Nov-2026: **demo tasks name no person.** Each is owned by a permission group (the
§8.1 group owner: `work.escalation.receive` for the lead's and the field supervisor's tasks, `work.escalation.top` for the
head's, `field.report.create` for the field tasks), so its holders over the place see it in My tasks; there is no watcher,
and escalations have no target. Person owners exist only behind `serp.demo_assign_staff = on`, which the **local stack**
sets with `SERP_LOCAL_DEMO_ASSIGN=1` and the tests set directly; `apply.mjs` deliberately has no such option.

**Field visits, reports and the sync log do name people**: the reporter, the visitors and the phones are users who already
hold a current role in the district, found at run time **by permission** (never by role name; nobody is created): a holder
of `field.report.create` with `field.report.read` sends the sample reports (the loader is the recorded creator of the
answers, so only a sender who may read reports can open them), one without it (field staff) makes visits, a scoped holder
of `work.escalation.receive` makes a joint inspection. **On a hosted district where field staff exist, the sample reports
name a real field worker as reporter** and the sync log names real field users; where none exist these rows are
**skipped** (the load prints a notice). The local stand-in has them in the first pilot (`crp1`, `ifc1`, `apm1`) and none
in the second.

**The loader never acts as a person (#413).** Reviews are system steps (`reviewed_by` null, no audit actor); the report
history the trigger writes at load (with the reporter as the actor of every step, also the reviews) is replaced by a tagged
history in order whose review steps have no actor. An acknowledged escalation must name who acknowledged it (check
constraint), so the default pack has none; only the assign mode records one, naming its target (note "Sample
acknowledgement (demo)"). A demo
**draft** report cannot be edited by its sender (only the creator changes a draft, and the creator is the loader); a
returned demo report can be corrected as a new version as usual.

Every row: `source_system = 'demo'`, `source_record_id = 'demo:<lgd>:<key>'`, id = a name-based UUID (version 3, MD5) of `serp-demo:<lgd>:<key>`. Legs and
milestones that the project spine writes from the template, and the task history (`work.task_events`) the task trigger
writes, are tagged the same way. Scheme enablements (`proj.programme_districts` has no `source_system`) carry
`settings.demo_source_record_id`. Every Wave 3 table has the standard columns, so no other alternative is needed.

## Commands

```sh
pnpm demo:gen     # regenerate supabase/demo/{load,remove}.sql
pnpm demo:check   # fail if the committed files differ from the generator (part of the test suite too)
pnpm --filter @serp/demo-data test
```

### Local dev stack

```sh
SERP_LOCAL_DEMO=1 pnpm dev:local          # fresh local database with the demo users AND the demo pack
SERP_LOCAL_DEMO=1 SERP_LOCAL_DEMO_PUBLIC=1 pnpm dev:local   # ... and one published sample lot per district (+ 2 products)
SERP_LOCAL_DEMO=1 SERP_LOCAL_DEMO_ASSIGN=1 pnpm dev:local   # ... demo tasks owned by the local demo users (watchers, inbox escalations)
```

The pack is loaded only when the local database is (re)built, after the demo users, so (with `SERP_LOCAL_DEMO_ASSIGN=1`) project assignments go to `pd1`,
`dpm1`, `apm1`, `pd2`; the field rows to `ifc1`, `crp1`, `apm1`; with `SERP_LOCAL_DEMO_ASSIGN=1` the tasks to `dpm1`, `apm1`,
`pd1`, `crp1`, `ifc1` (first pilot) and `pd2`. The e2e
suites do not set the variable (demo off by default).

### Hosted database (the lead)

Prerequisites: migration `20261129200000_portal_demo_status.sql` and the regenerated `supabase/seed/00_platform_catalogue.sql`
(setting default `demo.data.present = false`) are applied, and the portal build with the banner is deployed. For the
Wave 3 part: the Wave 3 migrations `20261130100000`–`20261130800100` are applied (tasks, field, sync log, import kit,
products, settings, wiring) with the two sample forms and the product categories seeded. The pack needs no migration of its
own.

```sh
# PowerShell:  $env:SERP_DEMO_DATABASE_URL = '<pooler URL of the postgres user>'
# Git Bash:    export SERP_DEMO_DATABASE_URL='<pooler URL of the postgres user>'
# Optional, to verify the server certificate: SERP_DEMO_DATABASE_CA_FILE=<path to the Supabase CA certificate>
node tools/demo-data/apply.mjs --load --dry-run   # runs everything and rolls back
node tools/demo-data/apply.mjs --load             # NO --with-public on the hosted database (owner decision 28-Nov-2026)
node tools/demo-data/apply.mjs --status           # demo rows per table, rows the platform wrote for them, districts with the banner on
node tools/demo-data/apply.mjs --remove --dry-run
node tools/demo-data/apply.mjs --remove           # [--include-showcase-edits], see below
```

The URL is read from the environment only, never printed, logged or stored. Use the database **owner** (RLS does not apply
to the owner; every trigger still runs: with no session user the guards treat the writes as system writes, and the
project stages move only through accepted events). Each run is **one transaction**: any error rolls everything back.
Both files are idempotent: a second load writes no row and no audit event; a second removal finds nothing.

**On the hosted database (owner decision 28-Nov-2026):** demo tasks are loaded unassigned (there is no option to assign
them), and the sample products stay **drafts**: do **not** use `--with-public` there (it would also publish a sample lot per
district and two sample products on the public site). The daily task job leaves the demo tasks alone (they are loaded
inactive) and makes no milestone task for the demo projects (they have no owner assignment, #186).

**Reloading over the earlier pack (once, on the hosted database).** The earlier pack assigned an owner and a reviewer (real
people) to each demo project. A default-mode `--load` removes those **demo-tagged** assignments (assignments staff added are
never touched) and sets any task the daily job made from a demo milestone inactive, then prints for each district
`demo: district …: removed N person assignment(s) on demo projects; M task(s) … set inactive`. Run `--load --dry-run`
first to see these lines without writing anything. A second load prints nothing (nothing left to change).

## Removal safety

`remove.sql` deletes only rows tagged demo, in foreign-key-safe order, then the banner setting and the tagged scheme
enablements (one that real targets now use is kept and only untagged), and finally asserts that no demo row is left in any
table. Audit rows (`audit.*`) are kept as history.

- **Real data that refers to demo data stops the removal; nothing is deleted.** Before deleting, every foreign key in the
  database that points at a row to be deleted is checked (read from `pg_constraint`, so tables added later are covered),
  plus import rows' `target_id`. Example: a real SHG federated to a demo VO, a real project linked to a demo FPO, a real
  lot with a demo producer or a demo commodity, a real task that waits for a demo task, a real report about a demo visit,
  a real lot of a demo product. The error lists each table and column; detach them, then run again. We chose to stop rather
  than detach automatically: silently re-pointing real records is a data change nobody reviewed.
- **Rows staff added to a demo record while showing it** (an event or unit on a demo project, a hire entry on a demo
  centre, a registration of a demo SHG, a match on a demo enquiry, a task on a demo project, a watcher, a manual reminder
  or an "Escalate now" on a demo task, a pulled-in link or an evidence file on a demo report or visit, a corrected version of
  a demo report) are parts of that record. They also stop the removal by default (listed in the error);
  `--include-showcase-edits` deletes them together with their demo record. A link between two institutions counts as such
  a part only when **both** institutions are demo records. An evidence file's row is deleted, its stored file is not (SQL
  does not touch storage objects): the removal prints its path to delete in the bucket.
- **Rows the platform itself wrote for a demo record** (#418) are derived and always go with it, without stopping the
  removal: the task history and the report history, the reminders and escalations the daily job (`work.run_due`, pg_cron on
  the hosted database) writes for overdue demo tasks, and the milestone tasks it makes for the demo projects (their owner
  assignments exist). `--status` lists them.
- Accepting or returning a pending demo event or report, verifying a demo record or editing it keeps it a demo row: it is
  removed.

## Notes

- The public site caches buyer lots (OPEN_DECISIONS #152): after removing a pack loaded `--with-public`, the "For buyers"
  page can show the sample lot until its cache refreshes.
- Demo rows shown as verified were verified by the loader as a system step (`verified_by` null); OPEN_DECISIONS #187.
- Project and unit codes are generated by the spine (`PRJ-<lgd>-<year>-<n>`), so demo projects take the next free numbers.
- Dates of the Wave 3 rows are relative to the load day: overdue / today / this week shift as days pass (a pack loaded a
  week ago shows its "today" tasks as overdue). The headers of sent reports carry the load time (the guard stamps it); their
  history is in order within the load.
- The public site caches products like lots: after removing a pack loaded `--with-public`, the products page can show the
  two sample products until its cache refreshes.
