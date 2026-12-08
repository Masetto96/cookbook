-- Test data for the LOCAL database only. `supabase db reset` loads it after
-- the migrations; it never runs against the hosted project.
--
-- Sign in with either user: type the email, then the 6-digit code from the
-- local mailbox at http://localhost:54324.
--   anna@example.com   (Anna)
--   marco@example.com  (Marco)
-- giulia@example.com is on the invite list but has no account yet: signing in
-- with it is what joining looks like. Any other address is refused.

insert into private.allowed_emails (email, name) values
  ('anna@example.com', 'Anna'),
  ('marco@example.com', 'Marco'),
  ('giulia@example.com', 'Giulia');

-- ---------------------------------------------------------------------------
-- Users (the on_auth_user_created trigger creates their profiles)
-- ---------------------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
) values
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-0000-0000-0000000000a1',
   'authenticated', 'authenticated', 'anna@example.com',
   extensions.crypt('cookbook', extensions.gen_salt('bf')), now(),
   '{"provider":"email","providers":["email"]}',
   '{"username":"anna","display_name":"Anna"}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-0000-0000-0000000000b2',
   'authenticated', 'authenticated', 'marco@example.com',
   extensions.crypt('cookbook', extensions.gen_salt('bf')), now(),
   '{"provider":"email","providers":["email"]}',
   '{"username":"marco","display_name":"Marco"}', now(), now(), '', '', '', '');

insert into auth.identities (
  id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at
)
select gen_random_uuid(), u.id, u.id::text,
       jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
       'email', now(), now(), now()
  from auth.users u
 where u.email in ('anna@example.com', 'marco@example.com');

update public.profiles
   set bio = 'Cucino per la famiglia la domenica.', avatar_key = 'lemon', avatar_color = 'saffron'
 where id = '00000000-0000-0000-0000-0000000000a1';

update public.profiles
   set bio = 'Pasta, sempre.', preferred_locale = 'en', avatar_key = 'moka', avatar_color = 'basil'
 where id = '00000000-0000-0000-0000-0000000000b2';

-- ---------------------------------------------------------------------------
-- Recipes
-- ---------------------------------------------------------------------------

insert into public.recipes (id, author_id, title, description, servings, kind, utensils, icon) values
  ('00000000-0000-0000-0000-00000000c001', '00000000-0000-0000-0000-0000000000a1',
   'Pasta al pomodoro', 'La salsa della nonna: pochi ingredienti, tanta pazienza.',
   4, 'savoury', '{stove,pot,pan}', 'pasta'),
  ('00000000-0000-0000-0000-00000000c002', '00000000-0000-0000-0000-0000000000a1',
   'Torta di mele', 'Soffice, con le mele a fettine sopra.',
   8, 'sweet', '{oven,baking_tin,whisk}', 'cake'),
  ('00000000-0000-0000-0000-00000000c003', '00000000-0000-0000-0000-0000000000b2',
   'Minestrone', 'Whatever vegetables are in the fridge.',
   6, 'savoury', '{stove,pot}', 'soup');

-- Marco's take on Anna's pasta ("Make it my way").
insert into public.recipes (id, author_id, parent_recipe_id, fork_note, title, description, servings, kind, utensils, icon) values
  ('00000000-0000-0000-0000-00000000c004', '00000000-0000-0000-0000-0000000000b2',
   '00000000-0000-0000-0000-00000000c001', 'Added chilli and a splash of the pasta water.',
   'Pasta al pomodoro piccante', 'Anna''s sauce, with a kick.',
   2, 'savoury', '{stove,pot,pan}', 'pasta');

insert into public.recipe_ingredients (recipe_id, position, line) values
  ('00000000-0000-0000-0000-00000000c001', 0, '320 g spaghetti'),
  ('00000000-0000-0000-0000-00000000c001', 1, '400 g pomodori pelati'),
  ('00000000-0000-0000-0000-00000000c001', 2, '1 spicchio d''aglio'),
  ('00000000-0000-0000-0000-00000000c001', 3, 'basilico, olio, sale q.b.'),
  ('00000000-0000-0000-0000-00000000c002', 0, '3 mele'),
  ('00000000-0000-0000-0000-00000000c002', 1, '200 g farina'),
  ('00000000-0000-0000-0000-00000000c002', 2, '150 g zucchero'),
  ('00000000-0000-0000-0000-00000000c002', 3, '3 uova'),
  ('00000000-0000-0000-0000-00000000c002', 4, '1 bustina di lievito'),
  ('00000000-0000-0000-0000-00000000c003', 0, '2 carrots'),
  ('00000000-0000-0000-0000-00000000c003', 1, '2 courgettes'),
  ('00000000-0000-0000-0000-00000000c003', 2, '1 can of borlotti beans'),
  ('00000000-0000-0000-0000-00000000c003', 3, '100 g small pasta'),
  ('00000000-0000-0000-0000-00000000c004', 0, '160 g spaghetti'),
  ('00000000-0000-0000-0000-00000000c004', 1, '200 g peeled tomatoes'),
  ('00000000-0000-0000-0000-00000000c004', 2, '1 dried chilli');

insert into public.recipe_steps (recipe_id, position, body) values
  ('00000000-0000-0000-0000-00000000c001', 0, 'Soffriggi l''aglio nell''olio, poi aggiungi i pelati schiacciati.'),
  ('00000000-0000-0000-0000-00000000c001', 1, 'Cuoci a fuoco basso per 20 minuti, sala.'),
  ('00000000-0000-0000-0000-00000000c001', 2, 'Scola la pasta al dente, saltala nel sugo con il basilico.'),
  ('00000000-0000-0000-0000-00000000c002', 0, 'Monta uova e zucchero, aggiungi farina e lievito.'),
  ('00000000-0000-0000-0000-00000000c002', 1, 'Versa nello stampo, copri con le mele a fettine.'),
  ('00000000-0000-0000-0000-00000000c002', 2, 'Inforna a 180 °C per 40 minuti.'),
  ('00000000-0000-0000-0000-00000000c003', 0, 'Dice the vegetables and cover them with water.'),
  ('00000000-0000-0000-0000-00000000c003', 1, 'Simmer for 40 minutes, add the beans and the pasta for the last 10.'),
  ('00000000-0000-0000-0000-00000000c004', 0, 'Make Anna''s sauce, crumbling the chilli into the oil with the garlic.'),
  ('00000000-0000-0000-0000-00000000c004', 1, 'Finish the pasta in the sauce with a ladle of its cooking water.');

-- ---------------------------------------------------------------------------
-- A little activity
-- ---------------------------------------------------------------------------

insert into public.follows (follower_id, followee_id) values
  ('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a1');

insert into public.comments (recipe_id, author_id, body) values
  ('00000000-0000-0000-0000-00000000c001', '00000000-0000-0000-0000-0000000000b2',
   'Made this tonight, perfect.');

insert into public.favorites (user_id, recipe_id) values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000c003');
