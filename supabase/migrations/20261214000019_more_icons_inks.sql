-- More to pick from: six recipe drawings next to the first twelve
-- (recipes.icon; app/assets/recipe_icons/*.svg), six inks next to the first
-- six (recipes.icon_color and profiles.avatar_color), and an apple among the
-- avatar drawings (profiles.avatar_key).
-- An app from before this shows the pot for a recipe drawing it doesn't know,
-- plain ink for an ink, and the wooden spoon for an avatar. It also saves what
-- it shows: editing a recipe there resets its drawing and ink, and changing
-- one half of an avatar resets the other half. Apps from this one on keep
-- what they don't know.

alter table public.recipes
  drop constraint recipes_icon_check,
  add constraint recipes_icon_check
    check (icon in ('pot','pasta','soup','bread','pizza','fish','meat',
                    'salad','cake','biscuits','tart','jar',
                    'rice','legumes','ovendish','greens','burger','saucepan')),
  drop constraint recipes_icon_color_check,
  add constraint recipes_icon_color_check
    check (icon_color in ('ink','tomato','basil','saffron','plum','olive',
                          'berry','paprika','cocoa','sea','blueberry','lavender'));

alter table public.profiles
  drop constraint profiles_avatar_color_check,
  add constraint profiles_avatar_color_check
    check (avatar_color in ('ink','tomato','basil','saffron','plum','olive',
                            'berry','paprika','cocoa','sea','blueberry','lavender')),
  drop constraint profiles_avatar_key_check,
  add constraint profiles_avatar_key_check
    check (avatar_key in ('spoon','whisk','moka','lemon','garlic',
                          'tomato','chili','mushroom','cheese','rolling_pin',
                          'broccoli','carrot','olives','apple'));
