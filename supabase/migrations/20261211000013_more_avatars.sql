-- More drawings to pick as an avatar: eight next to the first five
-- (profiles.avatar_key; the drawings are app/assets/avatars/*.svg).
-- An app from before this shows the wooden spoon for a key it doesn't know.

alter table public.profiles
  drop constraint profiles_avatar_key_check,
  add constraint profiles_avatar_key_check
    check (avatar_key in ('spoon','whisk','moka','lemon','garlic',
                          'tomato','chili','mushroom','cheese','rolling_pin',
                          'broccoli','carrot','olives'));
