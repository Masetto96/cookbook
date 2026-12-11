# Recipe icon colour — design

**Why:** make recipes look nicer in the UI. Today every recipe drawing is in the notebook's ink.

**Goal:** the cook can pick the colour a recipe's drawing is drawn in, from the same six inks avatars use.

**Non-goals:** no automatic colour per drawing or per kind (that is option B below; possible later); no free colour wheel; no colour for drafts made by voice or link beyond the default.

**Anti-goals:** a colour that is hard to read on night paper; existing recipes changing look without anyone choosing.

## Approaches

- **A. Pick per recipe; automatic = ink** (chosen). Existing recipes unchanged.
- B. Same picker, but automatic gives each drawing its own ink. More colour with no effort, but it restyles every existing recipe and the colour mapping would be our pick. Moving from A to B later only changes what "automatic" means.
- Free colour wheel: dropped. Clashes with the notebook look, and many colours vanish on night paper.

## Design

- **Data:** new nullable column `recipes.icon_color`, checked against `'ink','tomato','basil','saffron','plum','olive'` (the same set as `profiles.avatar_color`). Null = automatic = ink. A new migration adds it and puts it in the recipe view that already returns `icon`.
- **App model:** `Recipe.iconColor` (unknown values read as null). `saveRecipe` sends `icon_color`.
- **Drawing it:** `RecipeIcon` takes a colour key and draws it with `avatarInk` (day and night shades), so the list, the recipe page and the editor all show the colour.
- **Editor menu:** under the twelve drawings, a row of six ink dots (hand-ringed like the avatar picker, named with the existing `ink…` strings for screen readers). The drawings in the menu and the big drawing recolour as you pick. Picking a colour keeps the menu open; picking a drawing still closes it. Ink is the default: picking it stores null, and it shows as chosen when nothing is.
- **"Make it my way":** the copy starts with the original's colour, like it does with the drawing.
- **Automatic drawing + chosen colour:** the big drawing stays faint (as today) but in the chosen ink.

## Left to the builder

Exact spacing of the colour row; tests following the existing widget and repository tests.
