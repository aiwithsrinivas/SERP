---
helpKey: core.audit
helpKeys: [core.audit, core.recycle_bin]
related: [core.settings, core.delegation, content.products]
audience: District Admin, PD, State Admin, Platform Super Admin
language: en
translation: docs/kb/audit-and-recycle-bin.te.md
status: draft (audit explorer and recycle bin slice 1; to be loaded into kb.articles with the Help Centre)
---

# Audit log and recycle bin

## Audit log: who changed what, and when

**Administration → Audit log** lists every change to a record of your district (created, changed, deleted) and every
privileged action (an export, an import, a send-back, a restore). Nobody can edit or delete these entries.

- **What you see depends on your role, decided by the database.** A District Admin or PD sees the events of their own
  district. A State Admin may tick **All districts**. Only the Platform Super Admin sees platform events that belong to no
  district (for example a change to a role).
- **Filters:** dates (India time, at most 400 days at once; the last 7 days by default), module or record type, action,
  who made the change, and a record id. Click **History of this record** on an event to see everything that happened to
  that one record, or **Only this person** to see one person's changes.
- **Show changes** opens the field-level view: each changed field with its value before and after. Phone numbers, e-mail
  addresses, map coordinates and similar values are shown as **[masked]** for everyone; the list of masked fields is a
  setting kept by the Super Admin.
- **Details** opens one event: when, who, the roles they held at the time and a link back to the record.
- **Export CSV** downloads the events of your current filters (up to 5,000, newest first). The export is itself written to
  the audit log. Values are made safe for spreadsheets (a value starting with `=` cannot run as a formula).

## Recycle bin: deleted records can be restored for 30 days

When a record is deleted in the portal (for example **Delete** on a product draft in the Website Manager, or a removed buyer
lot, CHC hire entry, CHC equipment or IFC achievement), it is not destroyed. It goes to **Administration → Recycle bin**.

- Each card shows what the record is, when and by whom it was deleted, and the date after which it is deleted for good.
- **Restore** brings it back to its register. You need the recycle bin (District Admin and State Admin, as delegated by
  the Super Admin) **and** the right to edit that kind of record. You may add a reason; it is kept in the audit log.
- The record's own rules still apply. An approved item that was deleted stays locked; a published product needs someone
  who may publish; a restored buyer lot or CHC / IFC entry comes back **unchecked** and must be checked or verified again.
  If a record it belongs to is deleted too (for example the equipment of a hire entry), restore that one first. If a live
  record already uses the same name or address, change that record first.
- After **30 days** (a setting) a daily job deletes records permanently, except those that other records still refer to.
- **Delete permanently** is available only to the Platform Super Admin, who must type the code shown on the card. It is
  refused while other records still refer to the deleted one; nothing is ever deleted along with it silently.

## If something does not work

- *"You may not do this here"*: you do not hold the permission for this district, or the Super Admin has not delegated the
  recycle bin to your role here.
- *"The record's own rules do not allow this now"*: see the workflow of that record (for example send an approved item
  back to draft before deleting it).
