# Comment author → profile Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tapping a comment's avatar + name opens that person's profile.

**Architecture:** In `_CommentsSection`, each comment's avatar and name move into one `PaperTap` strip (like `_AuthorRow`) that pushes `/user/<authorId>`; the body sits below; the delete button stays separate.

**Tech Stack:** Flutter, go_router, flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-11-comment-author-profile-design.md`

## Global Constraints

- The comment body is not tappable.
- Tap target ≥ 48 px tall (`androidTapTargetGuideline`).
- Avatar + name read as one button by screen readers.
- No data, model, repository or database changes.

## Review Focus

- Own comment (author `u1` = me): tapping opens `/user/u1` and the shell shows the "mine" tab: covered by the test below.
- Long display name / large text: the strip must wrap, not overflow (`Flexible` name, as in `_AuthorRow`); `large_text_test.dart` already pumps recipe pages.
- Delete button still works and does not navigate: tapping it must open the confirm dialog only.

---

### Task 1: Comment author strip opens the profile

**Files:**
- Modify: `app/lib/ui/recipe_detail_screen.dart` (`_CommentsSectionState.build`, ~lines 662–688)
- Test: `app/test/follow_test.dart` (next to "the recipe page keeps comments folded until asked"; reuse `_top(router)` and `pumpNotebook`)

**Interfaces:**
- Consumes: `Comment.authorId`, `PaperTap`, `CookAvatar`, route `/user/:id`.
- Produces: nothing new.

- [ ] **Step 1: Write the failing tests** (wide and phone loop like the neighbouring test)

`'$name: a comment's author opens their profile'`: pump `/recipe/r1`, tap the `'2 comments'` heading, tap `find.text('Nonna Lia')` → `expect(_top(router), '/user/u3')`; `expect(tester.takeException(), isNull)`.

`'my own comment opens my profile'`: pump `/recipe/r1`, open comments, tap `find.text('Stefano')` within the comments → `expect(_top(router), '/user/u1')`.

`'tapping a comment's text stays on the recipe'`: tap `find.text('Brava! I add a drop of Marsala to the coffee.')` → `expect(_top(router), '/recipe/r1')`.

`'comment authors are large enough to tap'`: after opening comments, `await expectLater(tester, meetsGuideline(androidTapTargetGuideline))`.

- [ ] **Step 2: Run to see them fail**

Run: `cd app && flutter test test/follow_test.dart`
Expected: the two profile-opening tests FAIL (location stays `/recipe/r1`).

- [ ] **Step 3: Implement**

Each comment becomes a `Row`: `Expanded(Column[ Align(left, PaperTap(onTap: push '/user/${c.authorId}', child: Padding(vertical 10, right 8, Row(min)[CookAvatar 26, gap 8, Flexible(name text, n.bodyStrong 15)]))), Padding(left 34, Lines(c.body)) ])`, then the existing delete `IconButton` unchanged.

- [ ] **Step 4: Run the full suite**

Run: `cd app && flutter test && flutter analyze`
Expected: all pass (incl. `touch_targets_test`, `screen_reader_test`, `large_text_test`), no analyzer issues.

- [ ] **Step 5: Commit** (only these two files plus the spec and plan; leave the unrelated `repository.dart`/`repository_order_test.dart` changes alone)

```bash
git add app/lib/ui/recipe_detail_screen.dart app/test/follow_test.dart docs/superpowers/specs/2026-12-11-comment-author-profile-design.md docs/superpowers/plans/2026-12-11-comment-author-profile.md
git commit -m "Comments: tap who wrote it to open their profile"
```
