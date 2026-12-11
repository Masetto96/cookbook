# Easier way in: welcome email with a button, then an optional password

Date: 2026-12-09. Status: approved by the owner on 2026-12-09.

## Why

Today an invited person has to open the app, type their email, wait for an
email with a 6-digit code and type the code back. It works, but it's more
steps than it should be, especially on phones. The owner (the admin) wants
invited friends and family to get in with as little effort as possible, the
first time and every time after, on phones and computers, without the admin
ever handling anyone's password.

## Goals

1. **Automatic welcome email.** When the admin adds an address to the
   invite list, that person receives an email by themselves. The admin takes
   no other step.
2. **One tap the first time.** The email has a big **Open the cookbook**
   button that signs them in. The 6-digit code is in the same email, smaller,
   as a backup. Both last **24 hours**.
3. **Optional password for next time.** Right after their first sign-in, the
   cookbook offers to let them choose a password. They can skip it ("Not now").
   They can set or change it later from their profile.
4. **Login page with both ways in.** Email and password, plus "Send me a code
   by email" for people without a password or who forgot it.
5. **Codes keep working exactly as today**, for everyone, forever.

## Non-goals

- The admin never chooses, sees or sends a password.
- No reusable or shareable invite links.
- No sign-in by Google, Apple, etc.
- No changes to who can join: the invite list (`private.allowed_emails`) and
  the "Before User Created" hook stay the gate.
- No deep links into the Android/iOS apps: the button opens the web app on
  GitHub Pages.
- No separate "forgot password" email flow: "Send me a code" covers it. Once
  signed in with the code, they choose a new password from the profile.

## Anti-goals (failure even if it technically works)

- Someone not on the invite list gets an account, an email, or a password.
- A stranger can set a password on an invited person's account before that
  person first signs in. Today's safeguard (`forget_unconfirmed_password`)
  must keep holding.
- A mail scanner that "pre-clicks" links uses up the button before the
  person taps it.
- The button only works in the browser where the email was requested.
- Someone gets stuck: every dead end (expired button, forgotten password,
  skipped password) leads back to "Send me a code".
- The password step feels compulsory on day one.

## Constraints

- Supabase **free plan**: no Pro-only features. The leaked-password check
  (HaveIBeenPwned) is unavailable and stays off.
- Sign-in emails go out through **custom SMTP = the admin's Gmail** (app
  password). Email templates live in `supabase/templates/` and are **pasted
  into the dashboard by hand** whenever they change.
- Password rules: at least 8 characters, with lowercase, uppercase and a
  digit. **No symbol required** (decided by the owner, so family members don't
  give up). Today both production and `supabase/config.jsonc` say
  `lower_upper_letters_digits_symbols`; both change to
  `lower_upper_letters_digits`.
- The OTP lifetime (`mailer_otp_exp`, the same key for the button and the
  code) is 3600 s today in both places. It becomes 86400 s (24 h, Supabase's
  maximum).
- The app is Flutter (web on GitHub Pages at
  `https://masetto96.github.io/cookbook/`, hash URLs). `supabase_flutter` 2.x
  uses the PKCE flow by default.
- Access control lives in the database (RLS). The app uses only the public
  anon key.
- UI in four languages (it, en, es, fr). Every new string needs all four.
- Production `site_url` appears to still be `http://localhost:8080` (no drift
  reported by `supabase config diff` against the local value). Email links
  must not depend on it: either fix it to the GitHub Pages address or write
  the address into the templates.

## Approaches considered

1. **Tap-to-join email + code backup, then an optional self-chosen
   password.** *Chosen.* Easiest first entry; afterwards a password works on
   every device, including the iPhone home-screen icon, where a tapped link
   lands in a different browser storage. No passwords pass through the admin.
2. **Tap-to-join email only (no passwords).** Rejected: on phones a tapped
   link often opens in the mail app's own browser or in Safari rather than
   the home-screen icon. The person then looks logged out and must use the
   code anyway, which is confusing.
3. **Admin-chosen passwords sent by email.** Rejected: the admin would know
   and email everyone's passwords. It also needs a forgot-password flow anyway.
4. **Shareable invite link (WhatsApp).** Rejected: largest build, and a
   forwarded link lets anyone in.

## How it works (decided)

### Welcome email on adding someone

- Adding a row to `private.allowed_emails` (as today, in the SQL editor)
  fires an `after insert` trigger. The trigger asks Supabase Auth to send that
  address a sign-in email, the same request the app makes when someone types
  their email, through `pg_net`. pg_net and Vault are already used for the
  Resend admin emails.
- Because the address is new, Auth creates the account (the hook allows it,
  since the address is now on the list) and sends the **"Confirm sign up"**
  template. That template is the *welcome* email ("You've been invited to the
  Ricettario"). The **"Magic Link"** template is the everyday sign-in email.
  Both carry the button and the code.
- The trigger is fire-and-forget: if the email fails, the row is still added,
  and the person can always use the login page. *(Builder's call.)* No
  status column and no retries. Auth's email limits (per hour, per address
  per minute, and the single database IP) mean a big batch insert can drop
  emails silently, so the README says to add people a few at a time.
- **Removing or correcting an address** *(builder's call)*: because the
  account is now created as soon as the row is added, deleting the row (or
  changing its email) also deletes the matching auth user **if that user
  has never signed in** (`email_confirmed_at is null`). This way a mistyped
  address doesn't leave a live account behind. People who have already
  signed in are untouched, as today.
- **Already on the list on release day** *(builder's call)*: no backfill. Only
  rows added from now on send a welcome email. Anyone invited earlier who
  hasn't joined can use the login page as today.

### The button

- The link points at the web app with a one-time token hash, not at
  Supabase's default confirmation URL:
  `https://masetto96.github.io/cookbook/?token_hash={{ .TokenHash }}&type=<signup|magiclink|email>&email={{ .Email }}`.
- When the app starts and finds `token_hash` in the address, it calls
  `verifyOTP(tokenHash:, type:)` **straight away** (no "Continue" tap;
  decided by the owner), removes the parameters from the address, and goes
  on as signed in. The known risk is accepted: mail services that run links
  through a JavaScript-executing scanner (some work/school Microsoft
  accounts) can use up the button. Those people land on the expired-link
  page and ask for a new code.
  - *Why:* a PKCE link only works in the browser that requested it, and on
    phones the mail app often opens links elsewhere. Also, a scanner fetching
    the page doesn't run the app, so it doesn't use up the token.
- The button and the code are the same one-time key. Using either one uses
  up the other.
- **If the button has expired or was already used**, the app opens the login
  page with the email pre-filled (from `email=`) and a message: "This link has
  expired. We can send you a new one." There's a **Send me a new one** action.

### Login page

```
  Email      [ maria@gmail.com      ]
  Password   [ ••••••••             ]
             [  Log in  ]

  Forgot your password, or don't have one?
  → Send me a code by email
```

- Email + password calls `signInWithPassword`. A wrong email or password
  shows one generic message.
- "Send me a code by email" is today's code flow, unchanged (including "I
  already have a code").
- An address not on the invite list gets today's invite-only message, and no
  email is sent.

### Choosing a password

- Whenever the app opens signed in (not only right after a sign-in, so
  existing members with long-lived sessions get it too; *builder's call*), if
  the person has **no password yet** and **hasn't been offered one before**,
  the cookbook shows a "Choose a
  password for next time" screen with a **Not now** button. It's shown once;
  skipping it is remembered.
- The profile has **Set a password** (or **Change password** if they already
  have one), always available.
- Setting it uses `updateUser(password:)` while signed in, so the account is
  already confirmed and the existing safeguard is untouched.
- Rules are shown up front, in plain words, and Auth's weak-password error is
  translated.

### Config and dashboard

- `mailer_otp_exp` → 86400 in `supabase/config.jsonc` and in the production
  dashboard.
- `password_requirements` → `lower_upper_letters_digits` in both places.
- Fix production `site_url` and the redirect allow-list to the GitHub Pages
  address.
- Paste the updated "Confirm sign up" and "Magic Link" templates.
- README invite steps: "add the address; they get an email".

## Left to the builder

- How the app knows whether someone "has a password" and "was offered one".
  The client can't read that from the user object. A suggestion: a
  `security definer` function returning `encrypted_password <> ''`, plus a
  flag in `profiles` or user metadata for "offered".
- Where the trigger finds the project URL and anon key (Vault secrets, as
  for Resend), and how this works locally.
- The exact `type` values each template should put in the link, so that
  `verifyOTP` accepts them for new and existing users.
- Wording in it/en/es/fr.
- Tests: in the style of the existing `CodeSignIn` fake for the app, and
  `supabase/tests` for the trigger and functions.
