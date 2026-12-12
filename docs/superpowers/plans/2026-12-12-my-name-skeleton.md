# A skeleton while my name loads Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** While my profile loads, my tab and my page title show a faint drawing-and-name skeleton instead of "My recipes"; a failed load falls back to "My recipes"; a name of only spaces is refused by the database.

**Architecture:** One migration makes the profiles name check trim, and makes `handle_new_user` skip a blank sign-up name. In the app, `session.dart` gains a `myProfileFailed` notifier next to `myProfile`, so "null and not failed" means loading. A new `widgets/skeleton.dart` draws the faint dot and bar. `_IndexTab`, `_BottomTab` and `PageTitle` each get a `skeleton` flag that swaps the drawing and words for them and keeps the words as what screen readers hear.

**Tech Stack:** Supabase Postgres (migration, `supabase/tests/rls_test.sql`), Flutter, flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-12-my-name-skeleton-design.md`

**Branch:** `feature/my-name-skeleton` from `develop`.

## Global Constraints

- No shimmer or animation: the skeleton is static.
- Skeleton colour = the colour the text would have, at alpha 0.25. No new theme colours.
- While loading, screen readers hear "My recipes" (`l.tabMine`) on the tabs and the page title.
- Drawing sizes, as today: side tab 26, bottom tab 22, page title 40.
- Migrations ship on release, not by hand. New file: the next free number after `20261212000014` (reserved by the recipes-tab plan), e.g. `supabase/migrations/20261212000015_trimmed_names.sql`.
- No new strings, so no `.arb` changes.
- Tap targets stay 48 px (`touch_targets_test.dart`); large text still fits (`large_text_test.dart`).
- SQL tests run on a throwaway `postgres:16` container: `docker run -d --rm --name cookbook-rls-pg -e POSTGRES_PASSWORD=pg -p 127.0.0.1:54399:5432 postgres:16`, then `PGHOST=127.0.0.1 PGPORT=54399 PGUSER=postgres PGPASSWORD=pg supabase/tests/run_local_tests.sh`, then `docker stop cookbook-rls-pg`.

## Review Focus

1. **A failed load, then a later reload that works** (after saving my profile, or signing in again): the name and drawing show; the flag doesn't stick. Test in Task 2.
2. **Text at 2x on a small phone while loading:** the bar and dot fit the bottom tab without overflow. Test in Task 2.
3. **Tapping my tab while it's a skeleton:** it opens `/mine` like any other tab, and the open tab still shows the skeleton (in ink on paper). Test in Task 2.
4. **A stored name that is blank anyway** (old data, before the migration): after loading, "My recipes" with my drawing, not a skeleton. Test in Task 2.
5. **The page title while loading:** a header that screen readers call "My recipes", and no "My recipes" text on the page. Test in Task 3.

---

### Task 1: Names can't be only spaces

**Files:**
- Create: `supabase/migrations/20261212000015_trimmed_names.sql` (or the next free number)
- Test: `supabase/tests/rls_test.sql` (sign-up cases next to the "banned invite display name" block, about line 284; the update case after `select t.login('…0a')` at about line 296)

**Interfaces:**
- Produces: `profiles_display_name_check` = `char_length(btrim(display_name)) between 1 and 60`.
- Produces: `public.handle_new_user()` with the same body as in `20261208000011_invite_list.sql`, except the sign-up name is `nullif(btrim(new.raw_user_meta_data ->> 'display_name'), '')`.

- [ ] **Step 1: Write the failing tests**

```sql
-- next to the banned-name sign-ups (before `set role authenticated`)
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000f', 'spaces@example.com', '{"display_name":"   "}');
select t.ok((select display_name = 'spaces' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000f'),
            'a sign-up name of only spaces falls back to the e-mail name');

-- after select t.login('00000000-0000-0000-0000-00000000000a')
select t.fails($$update public.profiles set display_name = '   '
                  where id = '00000000-0000-0000-0000-00000000000a'$$, 'a name of only spaces is refused');
```

Check first that the id `…0f` isn't already used in `rls_test.sql`; if it is, pick a free one.

- [ ] **Step 2: Run the SQL tests** (see Global Constraints). Expected: FAIL on both new assertions (the sign-up insert fails the check, or stores `'   '`).
- [ ] **Step 3: Write the migration.** Steps, in order:
  1. `update public.profiles set display_name = username where char_length(btrim(display_name)) = 0;`
  2. Drop `profiles_display_name_check` and add it back with `btrim`.
  3. `create or replace function public.handle_new_user()` as in Interfaces. Keep `security definer`, `set search_path = ''`, and the `revoke execute … from public, anon, authenticated`.
- [ ] **Step 4: Run the SQL tests.** Expected: all pass, the two new ones included.
- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/20261212000015_trimmed_names.sql supabase/tests/rls_test.sql
git commit -m "Profiles: a name of only spaces is refused"
```

---

### Task 2: The skeleton on my tab

**Files:**
- Modify: `app/lib/ui/session.dart` (add `myProfileFailed`; `reloadMyProfile` sets it)
- Modify: `app/lib/app.dart:51-54` (on sign-out, `myProfileFailed.value = false`)
- Create: `app/lib/ui/widgets/skeleton.dart`
- Modify: `app/lib/ui/notebook_shell.dart` (`_IndexTab`, `_BottomTab`, and the two `mine` builders at about lines 563 and 629)
- Modify: `app/test/helpers/fake_repository.dart` (hold back or fail my profile)
- Test: `app/test/shell_test.dart`

**Interfaces:**
- Produces (`session.dart`): `final myProfileFailed = ValueNotifier<bool>(false);` with this rule: my profile is loading when `myProfile.value == null && !myProfileFailed.value`. `reloadMyProfile()` sets it to `false` before it fetches, and to `true` in its `catch`.
- Produces (`skeleton.dart`), both static, both wrapped in `ExcludeSemantics`, both painting `color.withValues(alpha: 0.25)`:
  - `class SkeletonDot extends StatelessWidget { const SkeletonDot({super.key, required this.size, required this.color}); }`: a filled circle `size` wide.
  - `class SkeletonBar extends StatelessWidget { const SkeletonBar({super.key, required this.height, this.width = 64, required this.color}); }`: a filled rounded rectangle (radius `height / 2`).
- Produces (`notebook_shell.dart`): `_IndexTab` and `_BottomTab` each gain `final bool skeleton` (default `false`). When it is true, the tab draws `SkeletonDot` (26 on `_IndexTab`, 22 on `_BottomTab`) where the drawing or icon goes and `SkeletonBar` where the words go. Both use the tab's `fg`. The bar's height is the label's font size after the tab's text scaler, so it grows with large text. `label` (what screen readers hear) is unchanged.
- Produces (`fake_repository.dart`): `Completer<void>? holdMyProfile;` (when set, `profile(myId)` awaits it first) and `bool failMyProfile = false;` (when true, `profile(myId)` throws).

- [ ] **Step 1: Write the failing tests** in `shell_test.dart`, for `('wide', Size(1440, 900))` and `('phone', Size(390, 844))`. `repo` is the `FakeRepository` from `setUp`; keep a reference to it.

```dart
testWidgets('$name: while my profile loads, my tab is a skeleton that says My recipes', (tester) async {
  repo.holdMyProfile = Completer();
  await pumpNotebook(tester, size: size, location: '/friends');
  expect(tab('My recipes'), findsOneWidget);
  expect(find.text('My recipes'), findsNothing);
  expect(find.descendant(of: tab('My recipes'), matching: find.byType(SkeletonBar)), findsOneWidget);
  expect(find.descendant(of: tab('My recipes'), matching: find.byType(SkeletonDot)), findsOneWidget);

  repo.holdMyProfile!.complete();
  await tester.pumpAndSettle();
  expect(tab('Stefano'), findsOneWidget);
  expect(find.byType(SkeletonBar), findsNothing);
});

testWidgets('$name: when my profile cannot load, my tab says My recipes', (tester) async {
  repo.failMyProfile = true;
  await pumpNotebook(tester, size: size, location: '/friends');
  expect(find.descendant(of: tab('My recipes'), matching: find.text('My recipes')), findsOneWidget);
  expect(find.byType(SkeletonBar), findsNothing);
  if (name == 'phone') expect(find.descendant(of: tab('My recipes'), matching: find.byIcon(Icons.menu_book_outlined)), findsOneWidget);

  // Review Focus 1: a later reload that works clears the failure.
  repo.failMyProfile = false;
  await reloadMyProfile();
  await tester.pumpAndSettle();
  expect(tab('Stefano'), findsOneWidget);
  expect(myProfileFailed.value, isFalse);
});

// Review Focus 3
testWidgets('$name: my tab opens /mine while it is a skeleton', (tester) async {
  repo.holdMyProfile = Completer();
  final router = await pumpNotebook(tester, size: size, location: '/friends');
  await tester.tap(tab('My recipes'));
  await tester.pumpAndSettle();
  expect(router.routerDelegate.currentConfiguration.uri.path, '/mine');
  expect(isSelected(tester, tab('My recipes')), isTrue);
  expect(find.descendant(of: tab('My recipes'), matching: find.byType(SkeletonBar)), findsOneWidget);
});

// Review Focus 4: set the fake's own name to '   ' for this test
testWidgets('$name: a blank stored name reads My recipes, with my drawing', (tester) async { … });
```

Plus one test outside the loop (Review Focus 2):

```dart
testWidgets('small phone, text at 2x, while my profile loads: nothing overflows', (tester) async {
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  repo.holdMyProfile = Completer();
  await pumpNotebook(tester, size: const Size(320, 640), location: '/friends');
  expect(tester.takeException(), isNull);
  expect(tester.getRect(tab('My recipes')).right, lessThanOrEqualTo(320));
});
```

In `setUp`, also reset `myProfileFailed.value = false`.

- [ ] **Step 2: Run** `cd app && flutter test test/shell_test.dart`. Expected: FAIL to compile (`SkeletonBar`, `holdMyProfile` and `myProfileFailed` don't exist yet).
- [ ] **Step 3: Implement** the Interfaces above. In both `mine` builders, use `ListenableBuilder(listenable: Listenable.merge([myProfile, myProfileFailed]), …)`. Pass `skeleton: me == null && !myProfileFailed.value`. When it's false, the label and drawing work as today (`myRecipesTitle`, `CookAvatar` or the book icon). Update the comment above the wide `mine` ("Until my profile loads it reads…") to match.
- [ ] **Step 4: Run** `cd app && flutter analyze && flutter test`. Expected: no issues, all tests pass (`touch_targets_test`, `large_text_test` and `screen_reader_test` included).
- [ ] **Step 5: Commit**

```bash
git add app/lib/ui/session.dart app/lib/app.dart app/lib/ui/widgets/skeleton.dart app/lib/ui/notebook_shell.dart app/test/helpers/fake_repository.dart app/test/shell_test.dart
git commit -m "My tab: a faint skeleton while my profile loads"
```

---

### Task 3: The skeleton on my page title

**Files:**
- Modify: `app/lib/ui/widgets/paper.dart` (`PageTitle`, about line 378)
- Modify: `app/lib/ui/home_screen.dart:106-113` (the title of `MyRecipesScreen`)
- Test: `app/test/shell_test.dart` (next to Task 2's tests)

**Interfaces:**
- Consumes: `SkeletonDot`, `SkeletonBar`, `myProfileFailed`, `FakeRepository.holdMyProfile` (Task 2).
- Produces: `PageTitle` gains `final bool skeleton` (default `false`). When it is true:
  - a `SkeletonBar` in `context.notebook.pageTitle`'s colour replaces the words. Its height is the title's font size after the text scaler, and it is about 140 wide, standing on the same rule as the words would.
  - The header's semantics label stays `text`.
  - `leading` is still used as given. `home_screen` passes `SkeletonDot(size: 40, color: <pageTitle colour>)`.

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('my page title is a skeleton while my profile loads', (tester) async {
  repo.holdMyProfile = Completer();
  await pumpNotebook(tester, location: '/mine');
  final title = find.byWidgetPredicate((w) => w is Semantics && w.properties.header == true && w.properties.label == 'My recipes');
  expect(title, findsOneWidget);
  expect(find.text('My recipes'), findsNothing);
  expect(find.byType(SkeletonBar), findsNWidgets(2)); // my tab and my title

  repo.holdMyProfile!.complete();
  await tester.pumpAndSettle();
  expect(find.text('Stefano'), findsWidgets);
  expect(find.byType(SkeletonBar), findsNothing);
});
```

If `PageTitle`'s header semantics don't carry the label as written, adjust the finder so it checks what a screen reader hears (`tester.getSemantics`), not how the tree is built.

- [ ] **Step 2: Run** `cd app && flutter test test/shell_test.dart`. Expected: FAIL (`find.text('My recipes')` finds the title).
- [ ] **Step 3: Implement** `PageTitle.skeleton` as in Interfaces. In `MyRecipesScreen`, listen to both notifiers as in Task 2 and pass `skeleton:` and the `SkeletonDot` leading while loading.
- [ ] **Step 4: Run** `cd app && flutter analyze && flutter test`. Expected: no issues, all pass.
- [ ] **Step 5: Commit**

```bash
git add app/lib/ui/widgets/paper.dart app/lib/ui/home_screen.dart app/test/shell_test.dart
git commit -m "My page: a faint skeleton title while my profile loads"
```

---

### Task 4: Check it on a real phone (manual, with Stefano)

**Files:** none.

- [ ] **Step 1: Build the APK** `cd app && flutter build apk --debug`. Expected: `✓ Built build/app/outputs/flutter-apk/app-debug.apk`.
- [ ] **Step 2: Stefano checks on a phone,** with a slow connection (Android developer options → network throttling, or a weak signal): on start the bottom tab shows the faint dot and bar, then my drawing and name, and nothing jumps sideways. With aeroplane mode on from the start, the tab says "My recipes" with the book icon. Expected: Stefano confirms both.
