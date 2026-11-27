---
helpKey: auth.sign-in
related: [auth.two-step, auth.invitation]
audience: all staff
language: en
translation: docs/kb/auth-sign-in.te.md
status: draft (to be loaded into kb.articles when the Help Centre is built)
---

# Signing in to the staff portal and two-step verification

## 1. Signing in

1. Open the staff portal address given by your DRDA.
2. Enter the email address your invitation was sent to and your password, then choose **Sign in**.
3. If your role needs two-step verification you are asked for a code next (section 2).
4. If you work in one district you go straight to its workspace. If you work in several, choose the district.

Accounts are created by your District Admin (**Add user**, with a temporary password you change at the first sign-in; see *Adding users*) or by invitation. There is no public sign-up. If you have no account, ask your District Admin.

**"The email or password is not correct."** Check the address and the password (capital letters count). After several
wrong attempts the portal makes you wait before you try again; the waiting time grows with more failed attempts.

**"Your account has no active assignment."** Your role has ended or has not started yet, or your account is suspended.
You are signed out. Ask your District Admin to check your assignment.

**Signed out after a while?** For safety the portal signs you out when you have not used it for some time: 30 minutes
for the Super Admin, State Admin, District Admin and Project Director, longer for other
roles. These limits are set by the platform, not by you.

## 2. Two-step verification

Two-step verification is optional, and we recommend it, especially for admins and Project Directors. Turn it on from
**My account**. After that you enter a six-digit code from an authenticator app every time you sign in.

**Setting it up (first time):**
1. Install an authenticator app on your phone (for example Google Authenticator or Microsoft Authenticator).
2. Sign in, open **My account** and choose **Set up two-step verification**.
3. Scan the QR code with the app, or type the key shown under it.
4. Enter the six-digit code the app shows and choose **Verify**.

**Every sign-in after that:** enter your password, then the current six-digit code from the app.

A code changes every 30 seconds and works only once. If a code is refused, wait for the next one. If you lose your
phone, contact your District Admin; do not share codes with anyone, including staff who ask for them.

Until you complete the code step, the portal shows you nothing from your district, even if you type an address
directly: the database itself refuses (ADR-23).

## 3. Forgot your password

1. On the sign-in page choose **Forgot your password?**
2. Enter your email and choose **Send reset link**. The message is the same whether or not the address has an account.
3. Open the link in the email soon (it expires) and choose a new password: at least 8 characters, with lower-case and
   capital letters and a digit.
4. Sign in again with the new password (and the two-step code if your role needs it).

## 4. Accepting an invitation

1. Open the invitation link from the email. It shows the district, your role and your area.
2. Check your name, choose a password (at least 8 characters, lower-case and capital letters and a digit) and choose
   **Create my account**.
3. Sign in. If your role needs two-step verification you set it up now (section 2).

The link works once and stops working after a set time. If it has expired or was withdrawn, ask the person who invited
you for a new one.

## 5. Language

Use **తెలుగు / English** at the top of any page. Your choice is saved on your profile.

_Developer note (not shown to users): on a developer machine the portal may run in "development mode" with a local
stand-in for sign-in. Demo accounts and passwords are in `.local/portal-dev/demo-credentials.json`, never real accounts._
