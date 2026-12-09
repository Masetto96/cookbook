# Easier sign-in (welcome email with a button, optional password) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Adding an address to the invite list emails that person a welcome email. The email has a one-tap **Open the cookbook** button (plus the 6-digit code), valid for 24 h. Once in, people may choose a password, and the login page accepts email + password or a code.

**Architecture:**
- **Database.** An `after insert` trigger on `private.allowed_emails` asks Supabase Auth (`POST /auth/v1/otp`, via pg_net and Vault secrets) to send the address a sign-in email. Since the address is new, Auth creates the account and sends the "Confirm sign up" template, which becomes the welcome email. A second trigger removes never-confirmed accounts when their row is deleted or its email changed. `public.has_password()` tells the app whether the signed-in member has a password.
- **Email button.** The button links to the web app with `?token_hash=…&email=…`. The app verifies it with `verifyOTP(tokenHash:, type: OtpType.email)` before the first frame. On failure, the login page opens pre-filled with "This link has expired".
- **Choosing a password.** A `/password` page offers the choice once (remembered in user metadata `password_offered`) and is reachable from the profile.

**Tech Stack:** Postgres (Supabase: pg_net, Vault, Auth hooks), plain-Postgres RLS tests, Flutter (`material_ui`, go_router, `supabase_flutter` 2.x, `package:web`), flutter_test, ARB l10n (en, it, es, fr).

**Spec:** `docs/superpowers/specs/2026-12-09-tap-to-join-email-design.md`

## Global Constraints

- The invite list (`private.allowed_emails`) and the `before_user_created` hook stay the only gate. Nothing here lets an unlisted address get an account or an email.
- The admin never chooses, sees or sends a password. Passwords are set only with `auth.updateUser(UserAttributes(password: …))` while signed in. `forget_unconfirmed_password` is not touched.
- OTP lifetime: `otp_expiry` 86400 (24 h). Password rule: `minimum_password_length` 8, `password_requirements` `lower_upper_letters_digits` (no symbol).
- Link format in both templates, exactly: `{{ .SiteURL }}/?token_hash={{ .TokenHash }}&email={{ .Email }}`. The app always verifies with `OtpType.email`.
- Vault secrets read by the database: `project_url` (e.g. `https://ttpieurqxchzdeuthyhn.supabase.co`) and `anon_key` (the public anon/publishable key). If either is missing, nothing is sent, so local databases and tests never email anyone (same rule as `private.email_admin`).
- Sends are fire-and-forget: a failed or refused send never refuses the insert. No status column, no retries, no backfill for rows that existed before the migration.
- Codes keep working exactly as today, including "I already have a code".
- No deep links into the Android/iOS apps. Link handling runs on web only; elsewhere it is a no-op.
- Wrong email or wrong password shows one generic message. It never reveals whether an address exists or has a password.
- Every new string exists in en, it, es, fr with the exact copy below (`l10n_test.dart` enforces the same keys and placeholders). Register: Italian/Spanish/French use the informal "tu" form, as the existing strings do.
- `flutter analyze` is clean, `flutter test` is green, and `./supabase/tests/run_local_tests.sh` passes at the end of every task.

### New and changed strings

| key | en | it | es | fr |
|---|---|---|---|---|
| `loginIntro` (changed) | Type your email and password. No password? We'll email you a code. | Scrivi la tua email e la password. Niente password? Ti mandiamo un codice per email. | Escribe tu correo y tu contraseña. ¿Sin contraseña? Te enviamos un código por correo. | Écris ton e-mail et ton mot de passe. Pas de mot de passe ? On t'envoie un code par e-mail. |
| `password` | Password | Password | Contraseña | Mot de passe |
| `loginWithPassword` | Log in | Entra | Entrar | Entrer |
| `loginNoPasswordLink` | Forgot your password, or don't have one? Send me a code by email | Password dimenticata, o non ce l'hai? Mandami un codice per email | ¿Olvidaste tu contraseña o no tienes? Envíame un código por correo | Mot de passe oublié, ou pas encore ? M'envoyer un code par e-mail |
| `loginNoPassword` | Type your password, or get a code by email below. | Scrivi la password, o fatti mandare un codice qui sotto. | Escribe tu contraseña o pide un código aquí abajo. | Écris ton mot de passe, ou demande un code ci-dessous. |
| `loginWrongPassword` | That email and password don't match. Try again, or get a code by email. | Email e password non corrispondono. Riprova, o fatti mandare un codice. | El correo y la contraseña no coinciden. Inténtalo de nuevo o pide un código. | L'e-mail et le mot de passe ne correspondent pas. Réessaie, ou demande un code. |
| `loginLinkExpired` | This link has expired or was already used. We can send you a new one. | Questo link è scaduto o è già stato usato. Possiamo mandartene uno nuovo. | Este enlace ha caducado o ya se usó. Podemos enviarte uno nuevo. | Ce lien a expiré ou a déjà servi. On peut t'en envoyer un nouveau. |
| `loginSendNewLink` | Send me a new one | Mandamene uno nuovo | Envíame uno nuevo | M'en envoyer un nouveau |
| `passwordOfferTitle` | Choose a password for next time | Scegli una password per la prossima volta | Elige una contraseña para la próxima vez | Choisis un mot de passe pour la prochaine fois |
| `passwordOfferText` | Next time you can log in with your email and this password, without waiting for an email. | La prossima volta potrai entrare con la tua email e questa password, senza aspettare un'email. | La próxima vez podrás entrar con tu correo y esta contraseña, sin esperar un correo. | La prochaine fois, tu pourras entrer avec ton e-mail et ce mot de passe, sans attendre d'e-mail. |
| `passwordRule` | At least 8 characters, with a lowercase letter, a capital letter and a number. | Almeno 8 caratteri, con una lettera minuscola, una maiuscola e un numero. | Al menos 8 caracteres, con una minúscula, una mayúscula y un número. | Au moins 8 caractères, avec une minuscule, une majuscule et un chiffre. |
| `passwordSave` | Save password | Salva la password | Guardar contraseña | Enregistrer le mot de passe |
| `passwordNotNow` | Not now | Non ora | Ahora no | Pas maintenant |
| `passwordSaved` | Password saved. | Password salvata. | Contraseña guardada. | Mot de passe enregistré. |
| `passwordSet` | Set a password | Imposta una password | Poner una contraseña | Choisir un mot de passe |
| `passwordChange` | Change password | Cambia la password | Cambiar la contraseña | Changer le mot de passe |
| `passwordShow` | Show password | Mostra la password | Mostrar la contraseña | Afficher le mot de passe |

## Review Focus

- **Tapping the button while already signed in**, on the same browser or after the link was already used. Nobody is signed out, no "expired" message appears, and the address bar is cleaned. → Task 3 test `a failed link while signed in changes nothing`.
- **Email addresses with `+`** (`maria+ricette@gmail.com`). `{{ .Email }}` is not URL-encoded, so `+` arrives as a space. The pre-filled address must still be `maria+ricette@gmail.com`. → Task 3 test `parses an email with a plus`.
- **Deleting a row for someone who already joined** must not delete their account (today's behaviour: the list doesn't lock members out). Fixing the case of an address (`Maria@x` → `maria@x`) must not delete an unconfirmed account that still matches. → Task 1 tests.
- **The password offer shows exactly once**, even when the member closes the tab on the offer page without choosing. Members who already have a password (accounts from the early email+password days) are never offered one. → Task 5 tests.
- **"Send me a code by email" with no email typed** shows today's bad-email message and sends nothing. A password typed into the field is never sent along with a code request. → Task 4 test.

---

### Task 1: Database: welcome email, clean-up of unused accounts, `has_password`

**Files:**
- Create: `supabase/migrations/20261209000002_easier_sign_in.sql`
- Modify: `supabase/tests/rls_test.sql` (new `-- Welcome email and passwords` section between the invite-list section and `-- Anonymous`, ~line 822)
- Modify: `README.md` (invite steps and Vault secrets)

**Interfaces:**
- Produces:
  - `private.send_welcome_email()`: trigger function, `after insert on private.allowed_emails for each row`.
  - `private.drop_unused_account()`: trigger function, `after delete or update of email on private.allowed_emails for each row`.
  - `public.has_password() returns boolean`: `security definer`, `stable`, executable by `authenticated` only. Task 5 calls it as `rpc('has_password')`.

- [ ] **Step 1: Write the failing tests** in `rls_test.sql`, as `reset role` unless noted:

```sql
-- No secrets: nothing is sent.
delete from net.sent;
insert into private.allowed_emails (email) values ('quiet@example.com');
select t.ok((select count(*) = 0 from net.sent where url like '%/auth/v1/otp'),
            'without project_url/anon_key no welcome email is asked for');

insert into vault.decrypted_secrets values
  ('project_url', 'https://proj.supabase.co'), ('anon_key', 'anon-test');
insert into private.allowed_emails (email, name) values (' Lia@Example.com ', 'Nonna Lia');
select t.ok((select count(*) = 1 from net.sent
              where url = 'https://proj.supabase.co/auth/v1/otp'
                and body = '{"email":"lia@example.com","create_user":true}'
                and headers ->> 'apikey' = 'anon-test'),
            'adding an address asks Auth to email it, trimmed and lower-cased');

-- Removing / correcting addresses.
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a1', 'lia@example.com');
insert into private.allowed_emails (email) values ('typo@gmial.com');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a2', 'typo@gmial.com');
update private.allowed_emails set email = 'typo@gmail.com' where email = 'typo@gmial.com';
select t.ok(not exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a2'),
            'correcting an address removes the account made for the typo');
select t.ok(not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'),
            'and its profile');
update private.allowed_emails set email = 'LIA@example.com' where lower(btrim(email)) = 'lia@example.com';
select t.ok(exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a1'),
            'changing only the case keeps the account');
delete from private.allowed_emails where lower(btrim(email)) = 'lia@example.com';
select t.ok(not exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a1'),
            'deleting an address removes an account that never signed in');
delete from private.allowed_emails where lower(btrim(email)) = 'maria@example.com';
select t.ok(exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000f1'),
            'deleting the address of someone who signed in keeps their account');
-- (f1 = maria: confirmed, with password '$2a$mine', by the invite-list tests above.
--  f2 = nina: unconfirmed, no password.)

-- has_password
set role authenticated;
select t.login('00000000-0000-0000-0000-0000000000f1');
select t.ok(public.has_password(), 'has_password is true for a member with a password');
select t.login('00000000-0000-0000-0000-0000000000f2');
select t.ok(not public.has_password(), 'has_password is false without one');
reset role;
select set_config('request.jwt.claims', '', false);
set role anon;
select t.fails($$select public.has_password()$$, 'anon cannot ask has_password');
reset role;
delete from vault.decrypted_secrets where name in ('project_url', 'anon_key');
```

`t.login(uid)` is the file's existing helper (line ~54).

- [ ] **Step 2: Run the tests and check they fail**

Run: `./supabase/tests/run_local_tests.sh`
Expected: FAIL at `adding an address asks Auth to email it`.

- [ ] **Step 3: Write the migration** `20261209000002_easier_sign_in.sql`. Start with a header comment in the style of `20261208000011_invite_list.sql` explaining the flow and the two Vault secrets.
  - `send_welcome_email`: `security definer`, `set search_path = ''`. Reads both secrets from `vault.decrypted_secrets` and returns if either is blank. Then `net.http_post(url := project_url || '/auth/v1/otp', headers := {apikey: anon_key, Content-Type: application/json}, body := jsonb_build_object('email', lower(btrim(new.email)), 'create_user', true))`. Send no `Authorization` header: the app is set up with a publishable key (`sb_publishable_…`), which Auth refuses as a Bearer token. Wrap it in `exception when others then raise warning` (as `email_admin` does) and return `null`.
  - `drop_unused_account`: `security definer`. On `DELETE`, or on `UPDATE` when `lower(btrim(old.email)) <> lower(btrim(new.email))`, run `delete from auth.users where lower(email) = lower(btrim(old.email)) and email_confirmed_at is null`. Profiles go with it through the existing `on delete cascade`.
  - `has_password`: `select coalesce(encrypted_password, '') <> '' from auth.users where id = auth.uid()`. Grant execute to `authenticated` only. Revoke from `public, anon`.
  - Revoke all on both trigger functions from `public, anon, authenticated`.
  - The plain-Postgres tests can't prove that, on real Supabase, the migration's owner (`postgres`) may `delete from auth.users`. Check it on `supabase start` by inserting and then deleting an unused invite. If it's refused, say so before going on rather than working around it.

- [ ] **Step 4: Run the tests and check they pass**

Run: `./supabase/tests/run_local_tests.sh`
Expected: exits 0, and the new `ok - …` lines are printed.

- [ ] **Step 5: Update the README**
  - Invite steps: "add the address; they get a welcome email".
  - Add people a few at a time: Auth's email limits can drop some emails from a big batch. Anyone who didn't get one uses the login page.
  - Deleting a row also removes the account if that person never signed in.
  - The two Vault secrets and how to create them: `select vault.create_secret('<value>', 'project_url');`.

- [ ] **Step 6: Commit**

```bash
git add supabase/migrations/20261209000002_easier_sign_in.sql supabase/tests/rls_test.sql README.md
git commit -m "Invite list: adding an address emails a welcome; unused accounts go with their row"
```

---

### Task 2: Email templates and Auth config

**Files:**
- Modify: `supabase/templates/sign_in_code.html` (the everyday sign-in, "Magic Link")
- Create: `supabase/templates/welcome.html` (the "Confirm sign up" template: first email to a new invitee)
- Modify: `supabase/config.jsonc` (auth section, ~lines 189–290)
- Modify: `README.md` (dashboard steps)

**Interfaces:**
- Produces: the link format from Global Constraints, which Task 3 parses.

- [ ] **Step 1: Add the button to `sign_in_code.html`**
  - Put it above the code: a filled button in the template's ink (`#3D405B` on `#F4F1DE`), table-based, so it works in Gmail and Outlook.
  - Label: "Apri il ricettario · Open the cookbook". `href` exactly as in Global Constraints.
  - The code stays below, smaller, introduced by "Oppure scrivi questo codice · Or type this code".
  - Add a line: "Il link e il codice valgono 24 ore e si usano una volta sola · The link and the code work for 24 hours, once."
  - The hidden preview line becomes "Apri il ricettario con un tocco · Open the cookbook with one tap".

- [ ] **Step 2: Create `welcome.html`** from the same layout.
  - Heading: "Benvenuto nel Ricettario! · Welcome to the Ricettario!"
  - Text: "Sei stato invitato a scrivere e scoprire ricette con noi. · You've been invited to write and share recipes with us."
  - Then the same button, code and 24-hour line.
  - Auth can also send this template to an invitee who never confirmed and later asks for a code. The wording must still read right then (no "just now", no inviter's name).

- [ ] **Step 3: Update `config.jsonc`**
  - `otp_expiry: 86400`
  - `password_requirements: "lower_upper_letters_digits"`
  - `template.confirmation.content_path: "./supabase/templates/welcome.html"`, with subject `"Benvenuto nel Ricettario / Welcome to the Ricettario"`
  - `template.magic_link` subject becomes `"Entra nel Ricettario / Log in to the Ricettario"`
  - Update the comment above `template` ("A new member gets "confirmation"…") to describe the button and code.
  - Leave `site_url` as `http://localhost:8080` (correct locally).

- [ ] **Step 4: Check it by hand locally**
  - Run `supabase stop && supabase start`, and serve the web app at `http://localhost:8080`.
  - Add `INSERT INTO private.allowed_emails (email) VALUES ('test@example.com');` and the two Vault secrets (the local API URL and the local anon key).
  - Open Mailpit at `http://127.0.0.1:54324`.
  - Expected: one "Benvenuto…" email whose button links to `http://localhost:8080/?token_hash=…&email=test@example.com`, with a 6-digit code below.

- [ ] **Step 5: README dashboard checklist** (production, done by the owner):
  1. Authentication → Sign In / Providers → Email: Password Requirements → "Lowercase, uppercase letters and digits"; Email OTP Expiration → 86400.
  2. Authentication → URL Configuration: Site URL `https://masetto96.github.io/cookbook`; add the same to Redirect URLs.
  3. Authentication → Emails: paste `welcome.html` into "Confirm sign up" and `sign_in_code.html` into "Magic Link", with the subjects above.
  4. Vault: `project_url`, `anon_key`.
  5. Afterwards, `supabase config diff` should show only the SMTP lines.

- [ ] **Step 6: Commit**

```bash
git add supabase/templates supabase/config.jsonc README.md
git commit -m "Emails: a button opens the cookbook, the code stays below; both last 24 hours"
```

---

### Task 3: The app opens the email link

**Files:**
- Create: `app/lib/ui/email_link.dart`
- Create: `app/lib/ui/address_bar_web.dart` and `app/lib/ui/address_bar_stub.dart` (conditional import, same pattern as `voice/recording_store_web.dart`)
- Modify: `app/lib/ui/login_screen.dart:11-31` (rename the interface, add methods)
- Modify: `app/lib/main.dart`
- Test: `app/test/email_link_test.dart`

**Interfaces:**
- Produces:
  - `abstract class EmailSignIn` (renamed from `CodeSignIn`): `Future<void> sendCode(String email)`, `Future<void> verifyCode(String email, String code)`, `Future<void> verifyLink(String tokenHash)`, `Future<void> signInWithPassword(String email, String password)`. Its Supabase implementation is `SupabaseEmailSignIn` (renamed from `SupabaseCodeSignIn`): `verifyLink` calls `verifyOTP(type: OtpType.email, tokenHash: tokenHash)`.
  - `class EmailLink { final String tokenHash; final String? email; static EmailLink? fromUri(Uri uri); }`
  - `final expiredLink = ValueNotifier<String?>(null);`: set to the link's email (or `''`) when a link fails while signed out. Task 4 reads it and clears it.
  - `Future<void> openEmailLink(EmailLink link, EmailSignIn auth, {required bool Function() signedIn})`
  - `void clearAddressQuery()`: web replaces the history entry with the same address minus the query. The stub does nothing.

- [ ] **Step 1: Write the failing tests** in `email_link_test.dart`:
  - `fromUri reads token_hash and email`: `https://x/cookbook/?token_hash=abc&email=lia@example.com#/` gives `tokenHash 'abc'` and `email 'lia@example.com'`.
  - `parses an email with a plus`: `?token_hash=abc&email=maria ricette@gmail.com` (the `+` decoded as a space) gives `email 'maria+ricette@gmail.com'`.
  - `no token_hash, no link`: `fromUri` returns null for `https://x/cookbook/#/mine` and for `?token_hash=`.
  - `a good link signs in and leaves expiredLink null` (fake `EmailSignIn` records `verifyLink('abc')`).
  - `a failed link while signed out sets expiredLink to the email`: `verifyLink` throws `AuthApiException('expired', statusCode: '403')`, and `expiredLink.value == 'lia@example.com'`.
  - `a failed link while signed in changes nothing`: same throw with `signedIn: () => true`, and `expiredLink.value == null`.
  - `a network error counts as failed`: a plain `Exception` gives the same result as the AuthException case.

  Reset `expiredLink.value = null` in `setUp`.

- [ ] **Step 2: Run and check they fail**

Run: `cd app && flutter test test/email_link_test.dart`
Expected: FAIL (`email_link.dart` doesn't exist).

- [ ] **Step 3: Implement `email_link.dart`, the address-bar files and the rename.**
  - In `fromUri`, replace spaces in `email` with `+` (addresses never contain spaces).
  - Rename across `login_screen.dart` and `test/login_screen_test.dart` (`FakeSignIn implements EmailSignIn`, with no-op stubs for the two new methods for now).

- [ ] **Step 4: Wire into `main.dart`**, after `Supabase.initialize` and before `runApp`:

```dart
final link = EmailLink.fromUri(Uri.base);
if (link != null) {
  await openEmailLink(link, const SupabaseEmailSignIn(),
      signedIn: () => Supabase.instance.client.auth.currentSession != null);
  clearAddressQuery();
}
```

  Note: `openEmailLink` should treat "already signed in" as "signed in before it ran", so capture `signedIn()` before calling `verifyLink`.

- [ ] **Step 5: Run the tests and check they pass**

Run: `cd app && flutter analyze && flutter test`
Expected: analyze reports no issues; all tests pass.

- [ ] **Step 6: Commit**

```bash
git add app/lib/ui/email_link.dart app/lib/ui/address_bar_*.dart app/lib/ui/login_screen.dart app/lib/main.dart app/test/email_link_test.dart app/test/login_screen_test.dart
git commit -m "The button in the email signs in; a used or old link says so on the login page"
```

---

### Task 4: Login page: password, code, expired link

**Files:**
- Modify: `app/lib/ui/login_screen.dart` (state and `_form`, ~lines 47–330)
- Modify: `app/lib/l10n/app_{en,it,es,fr}.arb` (the login keys from the table, plus `password`)
- Test: `app/test/login_screen_test.dart`

**Interfaces:**
- Consumes: `EmailSignIn.signInWithPassword` and `expiredLink` (Task 3).

**Behaviour:**
- **First step:**
  - Intro `loginIntro`, then the email field and a `password` field (`obscureText`, `AutofillHints.password`, with an eye `IconButton` whose tooltip is `passwordShow`).
  - Primary button `loginWithPassword`.
  - Below it, quieter: `_link(loginNoPasswordLink, _sendCode)`, then `_link(loginHaveCode, _haveCode)`.
  - Wrap the two fields in an `AutofillGroup` so browsers and phones offer saved passwords.
- **Log in:**
  - The email is checked as today (`_typedEmail`).
  - Empty password → `loginNoPassword`, and nothing is called.
  - `AuthException` with code `invalid_credentials`, `email_not_confirmed`, or status `400` → `loginWrongPassword`.
  - `429` → `loginTooManyTries`.
  - Anything else → `genericError`.
- **The code step** is today's, unchanged. Sending a code clears the password field.
- **Expired link:**
  - In `initState`, if `expiredLink.value != null`, pre-fill the email with it, show `loginLinkExpired` (normal ink, not error colour) above the fields, and make the primary button `loginSendNewLink` (calls `_sendCode`).
  - Clear `expiredLink.value`.
  - Typing in the password field brings back the normal **Log in** button.

- [ ] **Step 1: Write the failing tests** (update `FakeSignIn` to record `passwordLogins` and to throw `passwordError`):
  - `email and password log in`: enter `maria@example.com` and `Secret123`, tap **Log in**. `auth.passwordLogins == [('maria@example.com', 'Secret123')]`.
  - `a wrong password says so without saying which`: `passwordError = AuthApiException('x', statusCode: '400', code: 'invalid_credentials')`. `loginWrongPassword` is shown, and the fields keep their text.
  - `no password: asks for one, sends nothing`: tap **Log in** with an empty password. `loginNoPassword` is shown, and both `passwordLogins` and `sent` are empty.
  - `the code link sends a code to the typed email`: tap the `loginNoPasswordLink` text. `auth.sent == ['maria@example.com']`, and the code step is shown.
  - `the code link with no email sends nothing`: `loginBadEmail` is shown, and `sent` is empty.
  - `an expired link opens pre-filled`: set `expiredLink.value = 'lia@example.com'` before pumping. The email field reads `lia@example.com`, `loginLinkExpired` is shown, and tapping **Send me a new one** gives `sent == ['lia@example.com']`. `expiredLink.value` is null afterwards.
  - Keep the existing tests. Retarget `_askForCode` to tap the `loginNoPasswordLink` text, and its "the email step has one field" comment to `find.byType(TextField).first`.

- [ ] **Step 2: Run and check they fail**

Run: `cd app && flutter test test/login_screen_test.dart`
Expected: FAIL on the new tests.

- [ ] **Step 3: Add the strings** (all four ARB files, exact copy from the table), then run `flutter gen-l10n`.

- [ ] **Step 4: Implement the page.** Its doc comment no longer says "there are no passwords".

- [ ] **Step 5: Run the tests and check they pass**

Run: `cd app && flutter analyze && flutter test`
Expected: no issues; all tests pass, including `l10n_test.dart`.

- [ ] **Step 6: Commit**

```bash
git add app/lib/ui/login_screen.dart app/lib/l10n app/test/login_screen_test.dart
git commit -m "Login: email and password, or a code by email; an old link opens it pre-filled"
```

---

### Task 5: Choosing a password: the offer, the page, the profile entry

**Files:**
- Create: `app/lib/ui/password_screen.dart`
- Modify: `app/lib/data/repository.dart` (add `hasPassword`)
- Modify: `app/lib/router.dart` (route `/password`)
- Modify: `app/lib/app.dart` (run the offer check)
- Modify: `app/lib/ui/profile_screen.dart:182-212` (entry under the language choice, above Sign out)
- Modify: `app/lib/l10n/app_{en,it,es,fr}.arb` (the `password*` keys from the table)
- Test: `app/test/password_screen_test.dart`

**Interfaces:**
- Consumes: `public.has_password()` (Task 1).
- Produces:
  - `Future<bool> Repository.hasPassword()`: `rpc('has_password')`, null → false.
  - `abstract class PasswordAccount { bool get offered; Future<void> markOffered(); Future<bool> hasPassword(); Future<void> setPassword(String password); }`. `SupabasePasswordAccount` implements it:
    - `offered` reads `currentUser.userMetadata?['password_offered'] == true`.
    - `markOffered` calls `updateUser(UserAttributes(data: {'password_offered': true}))`.
    - `setPassword` calls `updateUser(UserAttributes(password: …))`.
  - `bool meetsPasswordRule(String p)`: length ≥ 8, plus at least one `[a-z]`, one `[A-Z]` and one `[0-9]`.
  - `Future<bool> shouldOfferPassword(PasswordAccount a)`: `!a.offered && !await a.hasPassword()`. Errors count as false (never block the app).
  - `Future<void> offerPasswordIfNeeded(GoRouter router, PasswordAccount a)`: if `shouldOfferPassword`, call `markOffered()` *first* (so it's shown once even if the tab is closed), then `router.go('/password?first=1')`.
  - `PasswordScreen({bool first = false, PasswordAccount? account})`
- Route: `GoRoute(path: '/password', pageBuilder: (_, s) => _page(s, PasswordScreen(first: s.uri.queryParameters['first'] == '1')))`, inside the `ShellRoute`.

**Behaviour:**
- **Title:**
  - `first` → `passwordOfferTitle` + `passwordOfferText`.
  - Otherwise `passwordChange` if `hasPassword()`, else `passwordSet`.
- **The form:** `passwordRule` text, one password field with the eye toggle (`passwordShow`), and an `AutofillGroup` with `AutofillHints.newPassword`.
- **Primary button `passwordSave`:**
  - If `meetsPasswordRule` fails, show `passwordRule` in error colour and don't call `setPassword`.
  - An `AuthException` with code `weak_password` gets the same message.
  - On success, show the snackbar `passwordSaved` and go to `/` (first) or pop (from the profile).
- **`passwordNotNow`:** only when `first`; goes to `/`.
- **When the offer runs** (`app.dart`):
  - In `initState` when already signed in.
  - On `AuthChangeEvent.signedIn` (code, password or link).
  - Skip it on the `signedIn` that a password login causes. The person has a password, and `shouldOfferPassword` already returns false through `hasPassword`, so no special case is needed.
- **Profile:** for `_isMe`, add a `TextButton.icon` (`Icons.key_outlined`) labelled `passwordChange`/`passwordSet` (from a `FutureBuilder` on `Repository.instance.hasPassword()`; `passwordSet` while loading). It does `context.push('/password')`.

- [ ] **Step 1: Write the failing tests** in `password_screen_test.dart`, with a `FakePasswordAccount` (fields `offered`, `has`, `marked`, `saved`, `setError`):
  - `meetsPasswordRule`: `'Ricetta12'` → true; `'ricetta12'`, `'RICETTA12'`, `'Ricettaaa'` and `'Ric12'` → false.
  - `shouldOfferPassword`: offered → false; has a password → false; neither → true; `hasPassword` throws → false.
  - `offerPasswordIfNeeded marks offered before going` (check `marked == true` and the router location `/password?first=1`). Also `does nothing when not needed` (the location stays `/`).
  - `first time: Not now goes home and saves nothing`.
  - `a password that breaks the rule is refused on the page`: `'ricetta'` → `passwordRule` shown in error, and `saved` is empty.
  - `a good password is saved`: `'Ricetta12'` → `saved == ['Ricetta12']`, and `passwordSaved` is shown.
  - `Auth's weak_password is shown as the rule`.
  - `from the profile, no Not now` (`first: false` → no `passwordNotNow` text; the title is `passwordSet` when `has` is false and `passwordChange` when true).

- [ ] **Step 2: Run and check they fail**

Run: `cd app && flutter test test/password_screen_test.dart`
Expected: FAIL (file missing).

- [ ] **Step 3: Add the strings**, run `flutter gen-l10n`, then implement `password_screen.dart`, `Repository.hasPassword`, the route, the `app.dart` hook and the profile entry. Add `hasPassword` to `test/helpers/fake_repository.dart` (returns false) if any profile test needs it.

- [ ] **Step 4: Run all tests**

Run: `cd app && flutter analyze && flutter test && cd .. && ./supabase/tests/run_local_tests.sh`
Expected: no issues; everything passes.

- [ ] **Step 5: Commit**

```bash
git add app/lib app/test
git commit -m "After the first sign-in, offer a password once; set or change it from the profile"
```

---

### Task 6: End-to-end check on the local stack

No new code; fix whatever this finds in the task it belongs to.

- [ ] **Step 1:** Run `supabase start`, the two Vault secrets, and `cd app && flutter run -d chrome --web-port 8080 --dart-define-from-file=env.local.json`.
- [ ] **Step 2:** Insert `nuovo@example.com` into the list. In Mailpit, tap the button. Expected: the cookbook opens signed in, then the "Choose a password" page. Tap **Not now**, and you're home. Reload: no offer.
- [ ] **Step 3:** Tap the same button again. Expected: the cookbook stays signed in, with no expired message, and the address bar has no `token_hash`.
- [ ] **Step 4:** Sign out. Tap the used button. Expected: the login page, pre-filled, with "This link has expired…". **Send me a new one** works; the new email's button signs in.
- [ ] **Step 5:** From the profile, **Set a password** `Ricetta12`. Sign out, log in with email + password. Expected: in. The profile now says **Change password**.
- [ ] **Step 6:** Wrong password → the generic message. "Send me a code by email" → a code signs in.
- [ ] **Step 7:** Delete `nuovo@example.com`'s row. Expected: the account stays (they signed in). Insert and delete `mai@example.com` without signing in. Expected: the account is gone from `auth.users`.
