---
helpKey: core.settings
helpKeys: [core.settings, core.delegation]
related: [portal.staff, market.hub, institutions.registry, content.website]
audience: State Admin, District Admin, PD, Platform Super Admin
language: en
translation: docs/kb/settings.te.md
status: draft (settings slice 1; to be loaded into kb.articles with the Help Centre)
---

# Settings, designations and delegation

**Administration → Settings** shows the values that change how the portal and the public website behave in your
district, for example the threshold below which an institution record counts as incomplete, or how precisely the public
"For buyers" pages show where a lot is.

## Platform default or this district's value

Every setting has a **platform default** that every district uses. Where it is allowed, a district may have **its own
value**. Each card shows:

- **In force in this district**: the value that applies now.
- **District value** or **Platform default**: where that value comes from. When the district has its own value, the
  platform default is shown next to it.
- **Who may change it**: "You can change this district's value", "Set by Super Admin", "Platform-wide: the same in every
  district" or "Not changed in the portal". Below it you see which roles may change it in this district.

## Change a value

1. Find the setting (they are grouped by module, for example *Institution Registry* or *Produce and buyers*).
2. Enter the **New value**. The editor fits the setting: On / Off, a list of allowed values, a number with its allowed
   range, an https address or a phone number.
3. Select **Save**. A value outside the rules is refused with a message; nothing is saved.

To go back to the platform default, select **Reset to default**. Your district's own value is removed and the default
applies again.

Every change is recorded. Select **Changes** on a card to see who changed it, when, and from which value to which.

## Who decides who may change what

Nothing is fixed in the software. The Platform Super Admin decides it in two places:

- the **settings catalogue** says whether a district may have its own value and which permission is needed;
- **Delegation** says which roles have that power, in every district or only in one.

If you see "Set by Super Admin", ask the Super Admin; they can change the value or delegate it.

## Platform defaults (Super Admin)

The Super Admin also sees the **Platform defaults** tab and changes the value every district uses. Some values are shown
but never changed from a screen, for example "Demo data loaded" (only the demo data pack sets it).

## Designations

**Settings → Designations** lists the staff designations of the DRDA-Velugu offices and the role suggested for each when a
person is added. A suggestion stays **To confirm** until the Super Admin (or a State Admin the Super Admin has allowed)
selects **Confirm**, or picks another role and confirms it. The list shows who confirmed and when. A designation never
gives access: access comes only from the roles assigned to a person.

## Delegation

**Administration → Delegation** (State Admin and District Admin) shows which manageable powers each role holds in your
district: **Allow** (may do it), **Request** (may prepare it; the Super Admin approves) or **Deny**. A district exception
wins over the row for all districts. Only the Super Admin adds, changes or removes rows, always with a reason; everyone
else reads "Set by Super Admin".

## If something does not work

- "You are not allowed to change this": the database refused the change; ask the Super Admin.
- "Someone else changed this first": reload the page and try again.
- "This setting is platform-wide": a district cannot have its own value for it.
