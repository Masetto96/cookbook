# Search my friends on the Friends tab

## Why

To find a friend by name quickly. Today a phone shows only the first 3 people
I follow; the rest are behind "See all", mixed in with everyone else.

## Goals

- A search field on the Friends tab that filters the people I follow by name,
  as I type.

## Non-goals

- Searching recipes (the Search tab does that).
- Searching people I don't follow (the Search tab and Find people do that).

## Anti-goals

- Clutter for someone with few friends: no field when there is nothing to search.
- A round trip per keystroke: filtering is local and instant.

## Approaches

- **A. Field on the Friends tab, shown only past 3 friends (chosen).** Shortest
  path to a friend, where I already am; hidden when the 3 visible rows already
  show everyone.
- B. Field on the "See all people" screen. Keeps Friends clean, but costs an
  extra tap and mixes in people I don't follow.

## Design

- **Where:** in `FriendsRecipesScreen` (`app/lib/ui/home_screen.dart`), a
  `RuledField` with the search icon, under the Friends title and above the
  friend rows. The same on a phone and on a spread (left page).
- **When:** only when I follow more than 3 people (`_phoneFriends`). Not
  autofocused.
- **Matching:** on the already-loaded `_friends` list, no network. A friend
  matches when the typed text, trimmed, is found anywhere in their display name
  or username, ignoring case and accents ("lu" finds "Lúcia").
- **Phone:** while the field has text, every match shows (no 3 cap) and "See
  all N people ›" is hidden; cleared, it is back to the first 3 and "See all".
- **No match:** a pencil note, "No friends match “{query}”".
- **Recipes:** unaffected by the search.
- **Strings** (en, es, fr, it; gender-neutral, French uses tu):
  - hint: Search friends / Busca entre tus amistades / Cherche parmi tes ami·es
    / Cerca tra le amicizie
  - no match: No friends match “{query}” / Ninguna amistad coincide con
    «{query}» / Aucun·e ami·e ne correspond à « {query} » / Nessuna amicizia
    corrisponde a «{query}»

## Left to the builder

- No clear (×) button: the field reuses the app's "Find by name" filter
  (`ListFilter`), which has none on My recipes, Saved or profiles.
- If a follow change reloads `_friends`, the typed text stays and the filter
  re-applies.
- Widget tests: field hidden at ≤3 friends, shown at 4+; typing filters; phone
  shows all matches and hides "See all"; no-match note; accent/case matching.
