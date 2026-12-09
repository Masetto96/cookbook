# Flat rings and bottom tabs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the grey twin wire rings with flat indigo rings (spread and phone), and on phones move the tabs to a row along the bottom with + New recipe in the middle, About and day/night going to the left margin.

**Architecture:** Everything lives in `app/lib/ui/notebook_shell.dart`. Rings move out of `_SpinePainter` into a new `_RingsPainter` painted *outside* `PaperSheet`'s clip (on the phone a ring arcs off the page's left edge). On phones `_Strip` is replaced by `_BottomTab`, laid out in a row by `_Tabs`; `_MarginMarks` grows two buttons on phones.

**Tech Stack:** Flutter (`material_ui`), go_router, flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-09-flat-rings-bottom-tabs-design.md`

## Global Constraints

- Rings: one stroke 3 px, every 64 px, colour `n.cover` by day and `Color(0xFF6F7399)` at night, flat shade offset 2.5 px down in `n.shadow` at alpha 0.18 day / 0.4 night. Holes radius 2.5 px. No shine, no blur, no twin rings.
- Spread: the 12 px gap and the inner-edge shadows stay as they are.
- Phone tab row order, left to right: Search, Mine, + New recipe, Friends, Saved. + New recipe is centred on the screen.
- Every tab at least 48 px tall and wide enough for `iOSTapTargetGuideline`.
- Wide screens: tabs on the right unchanged, including What is this? and the day/night switch.
- Semantics labels stay as today (`'+ New recipe'`, `'What is this?'`, `'Dark pages'`/`'Light pages'`, `'Close the notebook'`), so screen readers and tests find the same names.
- No new strings: labels come from the existing `l.tabSearch`, `myRecipesTitle(...)`, `l.newRecipe`, `l.tabFriends`, `l.tabSaved`, shrunk with `FittedBox(fit: BoxFit.scaleDown)` when long ("Nouvelle recette").

## Review Focus

- A long name on the Mine tab ("Maria Valentina") on a 320 px phone: shrinks to fit, no overflow. → Task 2 test at 320 × 640.
- Night theme on the phone: rings and the + tab still visible on the dark table. → Task 1 test checks the night colour.
- Short phone (640 px tall, keyboard-free): page plus tab row fit without overflow. → Task 2 test at 320 × 640.
- Opening What is this? on a phone and getting back: the back cover shows the tab row with nothing selected, and a tab opens the notebook again. → Task 3 test.
- Inside a recipe on the phone, the margin holds logo, back arrow, What is this?, day/night, top to bottom, without overlapping the title. → Task 3 test checks order and that the four do not overlap.

---

### Task 1: Flat rings

**Files:**
- Modify: `app/lib/ui/notebook_shell.dart` (`_Book` ~line 231, `_SpinePainter` ~246-329)
- Test: `app/test/shell_test.dart`

**Interfaces:**
- Produces: `@visibleForTesting List<double> ringCentres(double height)`, top-level in `notebook_shell.dart`: y of each ring, every 64 px, the set centred vertically (count = `((height - 64) / 64).floor()`, as today's formula with the new pitch). `@visibleForTesting Color ringColour(Notebook n)`.

- [ ] **Step 1: Write the failing tests**

```dart
test('rings every 64 px, centred', () {
  final ys = ringCentres(800);
  expect(ys.length, 11);
  for (var i = 1; i < ys.length; i++) expect(ys[i] - ys[i - 1], 64);
  expect(ys.first, closeTo(800 - ys.last, 0.01));
});

test('rings are the cover colour by day, lighter indigo at night', () {
  expect(ringColour(Notebook.day()), Notebook.day().cover);
  expect(ringColour(Notebook.night()), const Color(0xFF6F7399));
});

for (final size in [const Size(1440, 900), const Size(390, 844)]) {
  testWidgets('$size: the rings are drawn, no grey wire', (tester) async {
    await pumpNotebook(tester, size: size, location: '/friends');
    final book = tester.renderObject(find.byKey(const ValueKey('rings')));
    expect(book, paints..path(color: Notebook.day().cover));
    expect(book, isNot(paints..path(color: const Color(0xFF9A9DA6))));
  });
}
```

- [ ] **Step 2: Run them to see them fail**

Run: `cd app && flutter test test/shell_test.dart`
Expected: FAIL, `ringCentres` / `ringColour` not defined.

- [ ] **Step 3: Implement**

In `_Book`, wrap `PaperSheet` in `CustomPaint(key: const ValueKey('rings'), foregroundPainter: _RingsPainter(n, wide: wide), child: PaperSheet(...))` so rings are not clipped. `_SpinePainter` keeps only the gap and the shadows (and the phone's left-edge shadow); delete the twin-ring code and its `pitch`/`twin` constants.
`_RingsPainter`: on a spread, a hole 13 px each side of the middle and a quadratic arc between them rising 8 px, at each `ringCentres(size.height)`. On a phone, the hole 9 px in from the page's left edge and the arc going from it to 4 px left of the page, rising 7 px. On phones move the book's left edge from 4 to 8 so the ring stays on screen.

- [ ] **Step 4: Run the tests**

Run: `cd app && flutter test test/shell_test.dart && flutter analyze`
Expected: all pass, no issues.

- [ ] **Step 5: Commit**

```bash
git add app/lib/ui/notebook_shell.dart app/test/shell_test.dart
git commit -m "Flat indigo rings instead of grey twin wire"
```

### Task 2: Phone tabs along the bottom

**Files:**
- Modify: `app/lib/ui/notebook_shell.dart` (`build` ~150-223, `_Tabs` ~533-620, replace `_Strip` ~632-716)
- Test: `app/test/shell_test.dart`

**Interfaces:**
- Produces: `_BottomTab` with the same constructor as `_Strip` plus `bool big` (the + tab); `static const double out = 52` (how far a tab sticks out below the page), `under` reused from `_IndexTab.under`. The phone book rect becomes `Rect.fromLTRB(8, 6, box.maxWidth - 4, box.maxHeight - _BottomTab.out - 4)`.

- [ ] **Step 1: Split the existing cover-and-tabs test**

Keep the wide variant as it is. For the phone variant at 390 × 844:

```dart
const labels = ['Search', 'Stefano', '+ New recipe', 'Friends', 'Favorites'];
// left to right, all below the page, the + in the middle of the screen
final xs = [for (final l in labels) tester.getCenter(tab(l)).dx];
expect(xs, orderedEquals([...xs]..sort()));
expect(tester.getCenter(tab('+ New recipe')).dx, closeTo(195, 1));
for (final l in labels) {
  expect(tester.getSize(tab(l)).height, greaterThanOrEqualTo(48));
  expect(find.ancestor(of: tab(l), matching: find.byType(RotatedBox)), findsNothing);
}
expect(tab('What is this?'), findsNothing); // not a tab on phones (Task 3 puts it in the margin)
```

then the same taps on Friends, Search, Stefano, the tap-target guideline and the logo as today.

Add `testWidgets('a small phone with a long name: nothing overflows', ...)` at `Size(320, 640)` with the fake profile's name set to `'Maria Valentina'`, asserting `tester.takeException()` is null on `/friends` and on `/`.

- [ ] **Step 2: Run to see it fail**

Run: `cd app && flutter test test/shell_test.dart`
Expected: FAIL on the order / centre assertions.

- [ ] **Step 3: Implement**

`_Tabs` on phones: a `Row` along the bottom, positioned at `left: book.left, right: 4, top: book.bottom - _IndexTab.under, height: _BottomTab.out + _IndexTab.under`. Four equal `Expanded` tabs and a + tab 84 px wide in the middle, 4 px gaps. Each `_BottomTab`: tab colour, rounded bottom corners (7 px), the page's shade along its top edge when closed (`_TabShadePainter` rotated to the top), a 20 px icon over the label (`n.small`, w800, 11.5 px, one line, `FittedBox` scale-down). Icons: `Icons.search`, the user's `CookAvatar` (size 22) for Mine or `Icons.menu_book_outlined` until it loads, `Icons.add` (28 px) for +, `Icons.people_outline`, `Icons.favorite_border`. The open tab is `n.paper` and reaches up under the page so it joins it, as `_Strip` does sideways. The + tab is indigo (`n.tabs[NotebookTab.newRecipe.index]`) and sticks out 10 px further than the others. Delete `_Strip`. `_ThemeSwitch` is now only used on wide screens: drop its `wide` parameter.

- [ ] **Step 4: Run the tests**

Run: `cd app && flutter test && flutter analyze`
Expected: all pass (other screen tests pump at phone size too), no issues.

- [ ] **Step 5: Commit**

```bash
git add app/lib/ui/notebook_shell.dart app/test/shell_test.dart
git commit -m "Phone: tabs along the bottom, New recipe in the middle"
```

### Task 3: About and day/night in the phone margin

**Files:**
- Modify: `app/lib/ui/notebook_shell.dart` (`_MarginMarks` ~441-481, its `Positioned` in `build`)
- Test: `app/test/shell_test.dart`

**Interfaces:**
- Consumes: `NotebookShell`'s `_open(NotebookTab.about)` and `themeMode.choose(...)`.
- Produces: `_MarginMarks({required bool canPop, required bool wide, required VoidCallback onAbout})`.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('phone: What is this? and day/night are in the margin', (tester) async {
  final router = await pumpNotebook(tester, size: const Size(390, 844), location: '/recipe/r1');
  final order = ['Close the notebook', 'Back', 'What is this?', 'Dark pages'];
  final rects = [for (final l in order) tester.getRect(find.bySemanticsLabel(l))];
  for (var i = 1; i < rects.length; i++) {
    expect(rects[i].top, greaterThanOrEqualTo(rects[i - 1].bottom), reason: order[i]);
  }
  expect(rects.last.right, lessThanOrEqualTo(8 + 48)); // inside the margin

  await tester.tap(find.bySemanticsLabel('Dark pages'));
  await tester.pumpAndSettle();
  expect(Theme.of(tester.element(find.byType(NotebookShell))).brightness, Brightness.dark);

  await tester.tap(find.bySemanticsLabel('What is this?'));
  await tester.pumpAndSettle();
  expect(router.routerDelegate.currentConfiguration.uri.path, '/about');
  for (final l in ['Search', 'Stefano', '+ New recipe', 'Friends', 'Favorites']) {
    expect(isSelected(tester, tab(l)), isFalse, reason: l);
  }
  await tester.tap(tab('Friends'));
  await tester.pumpAndSettle();
  expect(router.routerDelegate.currentConfiguration.uri.path, '/friends');
});
```

In the phone cover test from Task 2, the `expect(tab('What is this?'), findsNothing)` line stays where it is (the cover is shut, so the margin is not shown).

- [ ] **Step 2: Run to see it fail**

Run: `cd app && flutter test test/shell_test.dart`
Expected: FAIL, `'What is this?'` not found.

- [ ] **Step 3: Implement**

On phones, `_MarginMarks` adds below the back arrow a 44 px `IconButton` (`Icons.help_outline`, `n.pencil`, tooltip and semantics `l.tabAbout`, calls `onAbout`) and the day/night button (same icon, key `'theme-switch'`, semantics and tooltip as `_ThemeSwitch`, no tab background). On wide screens `_MarginMarks` is unchanged. The margin is only shown while the notebook is open (as today), so on phones the theme and About are reachable from any open page, not from the covers: my call, as the covers already show every tab.

- [ ] **Step 4: Run the tests**

Run: `cd app && flutter test && flutter analyze`
Expected: all pass, no issues.

- [ ] **Step 5: Commit**

```bash
git add app/lib/ui/notebook_shell.dart app/test/shell_test.dart
git commit -m "Phone: What is this? and day/night in the margin"
```

### Task 4: Look at it

- [ ] **Step 1:** Update the doc comments on `NotebookShell` (line ~27) and `_Book` to describe flat rings and the bottom tab row.
- [ ] **Step 2:** Run the preview (`flutter run -d web-server --web-port 8765 -t test/preview/preview_main.dart`) and check wide and 390 px, day and night, on `/friends`, `/recipe/r1`, `/about` and the cover. Fix anything that looks off.
- [ ] **Step 3:** Commit.
