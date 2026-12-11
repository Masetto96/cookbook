# Comment author → profile

**Intent.** On a recipe's comments, tapping a person opens their profile.

**Goals.** Avatar + name of each comment is one tap target opening `/user/<authorId>`.
**Non-goals.** No data or database changes (comments already carry `author_id`; `/user/:id` exists).
**Anti-goals.** Tapping the comment text must not navigate (no accidental jumps while reading).

**Approaches.**
- *Avatar + name as one strip, text below* (picked): one target, one screen-reader button, mirrors the recipe author line (`_AuthorRow`).
- *Whole comment row tappable*: rejected; reading/scrolling taps would navigate.
- *Avatar and name tappable separately*: rejected; two targets for one thing, read twice by screen readers.

**Design.**
- In `_CommentsSection` (`app/lib/ui/recipe_detail_screen.dart`), each comment becomes: a `PaperTap` row (avatar + name, 48 px tall) → `context.push('/user/${c.authorId}')`; the body below; delete button stays separate on the right.
- Own comments open my own profile (shell already marks `/user/<myId>` as the "mine" tab).
- Test: tapping a comment's author name navigates to `/user/<authorId>`; touch-target and screen-reader tests still pass.
