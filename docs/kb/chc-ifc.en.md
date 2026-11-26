---
helpKey: chc.centres
helpKeys: [chc.centres, ifc.clusters]
related: [auth.sign-in]
audience: DPM, APM, PD, Module Admin, IFC Anchor, District Coordinator, District Admin
language: en
translation: docs/kb/chc-ifc.te.md
status: draft (CHC and IFC slice 1 + Wave 1 links; to be loaded into kb.articles with the Help Centre)
---

# Custom Hiring Centres and Integrated Farming Clusters

Both are in the left menu under *FPO & agri*: **CHCs** (Custom Hiring Centres) and **IFCs** (Integrated Farming
Clusters). You see a menu entry if your role lets you see that register in your district. Everything you do is checked
again by the system, so you only see the buttons you may use. An APM, IFC Anchor or District Coordinator sees and keeps
the records of their own mandal only.

**Nothing is filled in for you.** A new district starts with empty registers. Every figure on the overviews adds up the
entries made here.

## 1. Reported and verified

Every entry (a centre, an implement, a rate, a hire, a plan line, an achievement, …) is **Reported** when it is saved.
Someone else who holds the verify right in that area (for example the PD, a DPM or the APM of the mandal) checks it and
presses **Verify**; it is then **Verified**, with their name and the date.

- You cannot verify an entry you entered or changed last. The page says so instead of showing the button.
- If anyone changes a verified entry, it goes back to **Reported** and is checked again.
- A wrong entry is not deleted: **Remove** asks for a reason, and the reason stays in the **History** tab.

## 2. Custom Hiring Centres

| Screen | What you do there |
|---|---|
| **Overview** | Centres, equipment working and not working (with the reasons), hires and revenue this month and this financial year (from 1 April), centres per mandal |
| **Centres** | The list, with filters by name or village, mandal, status and "some not working". **Register a centre** (if you may create) |
| **Centre → Overview** | Place (LGD mandal and village), who runs it (the kind and the linked Institution Registry record), opening date, committee (number of members only), status, trust and **Verify** |
| **Equipment** | Every implement with type, make, condition and **Working / Not working**. Not working needs a reason, for example *Repair pending* or *No trained driver* |
| **Rate card** | The approved rate per equipment type and unit (hour, acre, day, trip), the local market rate and the approval reference. A new rate ends the earlier open rate the day before it starts |
| **Hire log** | Each hire after it is done: date, implement, hours/acres/days/trips, charges and the amount received. Leave the rate or the charges empty to use the rate in force. Only the hirer's name and village are recorded, **never a phone number** |
| **Maintenance** | Services and repairs with cost and the days the implement was out of use |
| **History** | Who added, changed, verified or removed what, and when. Values are not shown |

**Who runs a centre.** On the centre form, **Institution that runs it** links the record of the Institution Registry:
type part of the name or the official code in **Find in the Institution Registry**, then choose it in the list. Only
records you can see are offered, and only of the types that may run a CHC (set by the Platform Super Admin; today FPOs,
VOs and MSs). When you link one, *Run by* follows its type. Choose *Other* without a link for a body that is not in the
registry. The centre page then shows the institution's name, type and code, and opens its record when you click the name
(if you may open the Institution Registry). A record outside your area is shown as *Linked to a record outside your
area*. The system refuses a record of another district, a dissolved or merged one, or a type that may not run a CHC.
If the record is missing, add it in the Institution Registry first.

## 3. Integrated Farming Clusters

| Screen | What you do there |
|---|---|
| **Overview** | Clusters by phase and mandal, households covered against the target, LSCs by status, and plan vs achievement for a quarter (use *Previous quarter* / *Next quarter*) |
| **Clusters** | The list, with filters by code or name, mandal, phase and LSC status. **Register a cluster** (if you may create) |
| **Cluster → Overview** | Code, phase, primary mandal, target households and the **covered households count with its date and source**, the linked FPO (its name opens the FPO record), trust, and the areas covered (add further mandals or villages) |
| **Action plan** | The quarter's activities × months with the target and funding source; each cell shows achieved / target. **Record achievement** from a plan line |
| **Achievements** | Each achievement with its date, amount and **source** (required), and its trust level |
| **LSC** | Set up the Livelihood Service Centre: status (*Not started*, *Premises identified*, *Operational*), services offered and location. The service log records each service with the number of households served |
| **History** | As for centres |

**The cluster's FPO** is chosen on the cluster form with the same search box (**Linked FPO**); only FPO records of your
district that you can see are offered. The cluster list shows the FPO too.

Households are **counted, not listed**: no household names are kept in this release.

**Plan progress** is the average, over the quarter's plan lines, of achieved ÷ target (at most 100% per line). The
*Verified* figure counts verified achievements only.

## 4. When something is refused

You see a plain message, for example "Someone else changed this entry while you were editing" (reload the page and try
again), "You cannot verify an entry you entered or last changed", "This entry is not in your area", or "This institution cannot be linked here". Nothing changes
when a step is refused.

## 5. Not in this release

Public booking requests and free-slot calendars for CHCs, the CHC cashbook, photos of implements, the household register,
the quarterly compliance report, Anchor Person and CRP assignments, and loading data from Excel. Ask your District Admin
for the plan.
