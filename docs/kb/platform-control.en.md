---
helpKey: core.platform
helpKeys: [core.platform]
related: [core.settings, core.delegation, fieldapp.open]
audience: Platform Super Admin, State Admin
language: en
translation: docs/kb/platform-control.te.md
status: draft (Platform Control slice; to be loaded into kb.articles with the Help Centre)
---

# Platform control

**Administration → Platform control** is the Platform Super Admin's switchboard for the whole platform: districts,
modules per district, feature flags and maintenance mode. State Admins see only the **Modules** tab (from
**Settings → Modules**). Every change is checked in the database and recorded in the audit log.

## Districts

All 28 districts of the LGD list are registered, most of them **Planned**. Each card shows the status, whether the district
is onboarded, its domains and how many modules are switched on.

- **Status** moves a district along *Planned → Onboarding → Pilot → Live*, or to *Suspended*. Every change needs a
  **reason**. To suspend, you type the district code to confirm. Only **Pilot** and **Live** districts have a public
  website.
- **Names, branding and contact**: the English and Telugu names, the default language, the accent colour, a tagline and
  the office contact shown on the public site. They are form fields; the stored JSON is shown read-only for checking.
- The **LGD code** comes from the Local Government Directory and cannot be changed.
- **Domains**: add a hostname and set it *Pending*, *Active* or *Disabled*. This is **configuration only**: it does not
  change DNS or the hosting project. Activate a domain only after DNS and hosting are ready.

## Onboard a district

**Onboard a district** lists planned districts that are not set up yet. Choose one, add its Telugu name and default
language, and keep the default modules or choose your own (the modules they need are added). The district stays
**Planned**: nothing is public until you move it to Pilot or Live.

## Modules

Each module can be **Enabled**, **Disabled** or **Archived** in a district.

- **Disabled**: the module disappears from the menu and its pages say "Module not enabled in this district". Its data is
  kept.
- **Archived**: the module stays visible but is **read-only** for everyone. To archive, you type the module key.
- **Core** modules are always on. A module cannot be switched off while another module that needs it is on; the message
  names that module.

Who may change modules: the Super Admin, and a State Admin by delegation. A District Admin sees the list read-only unless
the Super Admin gives the district an exception (**Settings → Delegation**).

## Feature flags

Flags switch optional features on or off, for all districts (**Global**) or for one district. Every change needs a reason.
Example: *Install hint in the field app* shows how to install the field app on a phone; switch it off where phones are set
up centrally.

## Maintenance

- **Banner**: a maintenance notice on every portal page.
- **Read-only**: the notice, and nobody except the Platform Super Admin can save changes. Every save in the district is
  refused with a message.

You can set it for the whole platform or one district; the stronger one applies. Write the notice in English and Telugu
or leave it empty for the standard text.

## Related

- Settings and delegation: `core.settings`, `core.delegation`.
- Design: PLATFORM_CONTROL_INTEGRATIONS_AI §1, DATABASE_DESIGN §3.5, ADR-26.
