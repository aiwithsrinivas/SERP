---
helpKey: portal.add-user
helpKeys: [portal.add-user, auth.temporary-password]
related: [portal.staff, portal.invite, auth.sign-in, auth.two-step]
audience: District Admin, State Admin, Platform Super Admin; every new staff member (section 3)
language: en
translation: docs/kb/add-user.te.md
status: draft (Add user, 29-Nov-2026; to be loaded into kb.articles with the Help Centre)
---

# Adding users, temporary passwords and deactivating accounts

## 1. Who can add users

District Admins (in their own district), State Admins (any district) and the Platform Super Admin can add users. You can
give only roles **below your own level**, and only in **your own area**: a District Admin can add a DPM, APM, CRP or other
lower role for the whole district or for one mandal, but not a PD or another District Admin. Other roles (PD, DPM, APM,
CRP, …) do not see the **Add user** button. The rules are checked by the database, not only by the screen.

## 2. Add a user

1. Open **Staff & users** and choose **Add user** (or **Add user** in the menu).
2. Enter the person's **full name** and **official email**. The email is what they sign in with.
3. Optionally enter an **office phone**.
4. Choose the **role** (the list shows only roles you may give) and the **area**: the whole district or one mandal.
5. Choose **Create account**.

The next screen shows a **temporary password** once.

- Choose **Copy password**, or write it down.
- Give it to the person **yourself, in person or by phone**. Never send it by email, WhatsApp or another chat.
- The password is not stored anywhere and cannot be shown again. If it is lost, use **Reset password** (section 4).

If the email already has an account (for example in another district), the account is not created; ask the platform team
to give that person a role in your district. If anything fails, nothing is created and you can simply try again.

Prefer to let the person choose their own password from an email link? Use **Invite by email** instead. Invitation emails
work only once the email service is set up.

## 3. For the new user: the first sign-in

1. Open the staff portal and sign in with your email and the **temporary password** you were given.
2. The portal asks you to **set your own password** before anything else: at least 8 characters, with lower-case and
   capital letters and a digit. It must be different from the temporary password.
3. If your role requires two-step verification, the portal then asks you to set up an authenticator app
   (see *Signing in to the staff portal and two-step verification*).
4. You then land in your district with the menus your role allows.

Until you set your own password you cannot see any data.

## 4. Reset a password, deactivate or reactivate an account

Open **Staff & users** and choose the person's name (names are links only for accounts you may manage).

- **Reset password** creates a new temporary password, shown once, like section 2. The old password stops working and the
  person must set their own password again at the next sign-in. If they use two-step verification, they still need their
  code.
- **Deactivate account**: the person can no longer sign in or see any data. Their roles and history are kept.
- **Reactivate account** gives the access back with the same roles.

You cannot change your own account here, or an account with a role at or above yours.

## 5. What is recorded

Adding a user, every password reset, password change, deactivation and reactivation is written to the audit log with who
did it and when. Passwords themselves are never recorded.
