---
helpKey: tasks.my-tasks
helpKeys: [tasks.my-tasks, tasks.board, tasks.templates, tasks.rules]
related: [projects.register, auth.sign-in]
audience: every staff role of a district (CRP, IFC Anchor, APM, District Coordinator, DPM, Module Admin, PD, District Admin, State Admin)
language: en
translation: docs/kb/tasks.te.md
status: draft (tasks slice 1; to be loaded into kb.articles with the Help Centre)
---

# My tasks, reminders and escalation

**My tasks** is in the left menu under *Field ops*. Everyone with a role in the district has it. It shows the tasks
**you own**, the tasks your **group** owns (for example "everyone who receives escalations in this area"), the tasks you
**watch**, and the tasks that were **escalated to you**. Everything you do is checked again by the system, so you only see the
buttons you may use.

**Nothing is filled in for you.** A district starts with no tasks and no templates.

## 1. My tasks

- The four boxes at the top count your open tasks: **Overdue**, **Due today**, **This week** and **Escalated to you**.
- **Escalated to you**: a colleague's task that is late or blocked reached you on the escalation ladder. Press
  **Acknowledge** (you may add a note for the owner). The owner sees your acknowledgement, and the next level waits for a few
  days.
- **Reminders**: the latest reminders on your open tasks. Reminders are shown **in the portal only**; no email or SMS is sent yet.
- Your tasks are grouped **Overdue · Due today · This week · Later · Waiting · Blocked · Done**. *Waiting* = the task waits for
  another task. Open a card to work on the task.

## 2. Working on a task

On the task page, under *What you can do*:

- **Start** (in progress), **Blocked** (say why; a task blocked too long is escalated), **Mark done** (an optional note).
- A task that is **done by sending a form** (for example a monthly report) closes by itself when the report is sent from the
  field form. A task that comes from a **project milestone** closes when the milestone is reached.
- Supervisors (APM, District Coordinator, IFC Anchor, DPM, District Admin) can also **change** the title, date or place,
  **reassign** the task, add **watchers**, **Remind owner**, **Escalate now** and **Cancel** it (with a note).
- **History** lists every change, every reminder sent and every escalation with who received it and who acknowledged it.

## 3. New task

Press **New task** on My tasks: a title (English and Telugu), details, the due date (not in the past), the priority, the
place (leave the mandal empty for a district-wide task; you can only choose places in your own area) and the owner (you, or a
person of the district). One owner per task.

## 4. Team board

**Team board** (for supervisors) shows every task in your area. Group it **by owner** (workload: open, overdue, blocked),
**by mandal** or **by due date**. The **escalation queue** lists tasks escalated and not yet acknowledged.

## 5. Task templates (the reporting calendar)

**Templates** create tasks by themselves: **every month** on a day (a short month uses its last day), **every week** on a day,
or **once**. A template says who owns the tasks with a **permission** (everyone who holds it in the template's area gets one
task each, or one shared task for the group), how many days before the due date the task appears, the reminder days, and
optionally the **form** whose report closes the task.

- Two **configuration examples** are listed ("CRP monthly SHG visit", "IFC monthly report, due 5th"). They never create tasks.
  Press **Copy to this district**, check every field, save.
- A new template starts **switched off**. Check the **next occurrences** on the template page, then press **Switch on**. Its
  tasks appear when the task job next runs.
- The PD and the District Admin manage templates when the Super Admin has delegated it to them; others can read them.

## 6. Reminder rules

**Reminder rules** (PD, District Admin) shows the rules in force: reminders 2, 1 and 0 days before the due date, a daily reminder
while overdue, the Sunday shift (a Sunday reminder comes on Saturday) and the **escalation ladder** (after 1, 3 and 7 days
overdue: the nearest supervisor, the next one up, then the district head). You may change the settings the Super Admin has
delegated to your role (reminder days, daily reminder, Sunday shift, channels). A setting left on **Platform default** follows
the platform. The ladder, the blocked threshold and the acknowledgement hold are set by the Super Admin.

## Good to know

- Reminders and escalations are created by a daily **task job**. Until it is scheduled on the live system, they appear only
  when it is run.
- Only in-app delivery exists today. Email starts when an approved provider is set up; SMS and WhatsApp are not used.
