-- Notebook batch (spec: docs/superpowers/specs/2026-12-07-notebook-voice-moderation-design.md)
--  * profiles: drawn avatars (avatar_key + avatar_color) instead of a photo path
--  * recipes: utensils from a fixed set; a drawn dish icon instead of a cover photo
--  * photo storage closed: the photos bucket's policies are dropped
--  * word filter: a private list of vulgar words, enforced by triggers
--
-- Tables are altered in place, so their RLS policies, grants and triggers stay.

create extension if not exists unaccent with schema extensions;

-- ---------------------------------------------------------------------------
-- Drop dependants of profiles.avatar_path and recipes.cover_photo_path
-- (recreated below)
-- ---------------------------------------------------------------------------

-- search_recipes returns setof recipe_cards, so it must go before the view.
drop function if exists public.search_recipes(text, text, integer, integer);
drop view if exists public.recipe_cards;
-- Its result columns change, which create or replace cannot do.
drop function if exists public.search_people(text);

-- ---------------------------------------------------------------------------
-- Profiles: drawn avatars, no photos
-- ---------------------------------------------------------------------------

alter table public.profiles
  drop column avatar_path,
  add column avatar_key text not null default 'spoon'
    check (avatar_key in ('spoon','whisk','moka','lemon','garlic')),
  add column avatar_color text not null default 'ink'
    check (avatar_color in ('ink','tomato','basil','saffron','plum','olive'));

-- ---------------------------------------------------------------------------
-- Recipes: utensils from a fixed set (no duplicates, kept in the set's order);
-- a drawn dish icon replaces the cover photo. icon null = the app chooses
-- (pot for savoury, cake for sweet).
-- ---------------------------------------------------------------------------

alter table public.recipes
  drop column cover_photo_path,
  add column utensils text[] not null default '{}'
    constraint recipes_utensils_check
    check (utensils <@ array['oven','stove','pot','pan','baking_tin',
                             'mixer','blender','whisk','rolling_pin','scale']::text[]),
  add column icon text
    constraint recipes_icon_check
    check (icon in ('pot','pasta','soup','bread','pizza','fish','meat',
                    'salad','cake','biscuits','tart','jar'));

-- ---------------------------------------------------------------------------
-- Photo storage: no more uploads or reads. The bucket row itself is left in
-- place (Supabase blocks direct deletes from storage tables); delete the
-- "photos" bucket in the dashboard.
-- ---------------------------------------------------------------------------

drop policy if exists "photos: members can read" on storage.objects;
drop policy if exists "photos: upload to own folder" on storage.objects;
drop policy if exists "photos: update own folder" on storage.objects;
drop policy if exists "photos: delete own folder" on storage.objects;

-- Dedupe utensils and keep published_at in sync with status.
-- Unknown or null entries are kept so the check constraint rejects them.
create or replace function public.recipes_before_write()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.utensils := coalesce(
    (select array_agg(u order by array_position(
              array['oven','stove','pot','pan','baking_tin',
                    'mixer','blender','whisk','rolling_pin','scale']::text[], u), u)
       from (select distinct u from unnest(new.utensils) as x(u)) s),
    '{}');

  if new.status = 'published' and (tg_op = 'INSERT' or old.status <> 'published') then
    new.published_at := now();
  elsif new.status = 'draft' then
    new.published_at := null;
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Read model: recipe cards with counts (RLS of the caller applies)
-- ---------------------------------------------------------------------------

create view public.recipe_cards
with (security_invoker = true)
as
select
  r.id,
  r.author_id,
  p.username          as author_username,
  p.display_name      as author_display_name,
  p.avatar_key        as author_avatar_key,
  p.avatar_color      as author_avatar_color,
  r.parent_recipe_id,
  r.fork_note,
  r.title,
  r.description,
  r.kind,
  r.servings,
  r.utensils,
  r.icon,
  r.status,
  r.published_at,
  r.created_at,
  r.updated_at,
  (select count(*) from public.cooked_it ci where ci.recipe_id = r.id) as cooked_count,
  (select count(*) from public.comments c where c.recipe_id = r.id)    as comment_count,
  (select count(*) from public.recipes f where f.parent_recipe_id = r.id) as fork_count
from public.recipes r
join public.profiles p on p.id = r.author_id;

revoke all on public.recipe_cards from public, anon, authenticated;
grant select on public.recipe_cards to authenticated;

-- ---------------------------------------------------------------------------
-- RPC: search recipes (unchanged from 003, recreated with the view)
-- ---------------------------------------------------------------------------

create function public.search_recipes(
  q          text default null,
  kind       text default null,
  page_size  integer default 20,
  page       integer default 0
)
returns setof public.recipe_cards
language sql
stable
security invoker
set search_path = ''
as $$
  select rc.*
    from public.recipe_cards rc
   where rc.status = 'published'
     and (search_recipes.kind is null or rc.kind = search_recipes.kind)
     and (
       q is null or btrim(q) = ''
       or rc.title ilike '%' || btrim(q) || '%'
       or rc.description ilike '%' || btrim(q) || '%'
       or exists (select 1 from public.recipe_ingredients i
                   where i.recipe_id = rc.id and i.line ilike '%' || btrim(q) || '%')
     )
   order by rc.published_at desc
   limit least(greatest(page_size, 1), 50)
  offset greatest(page, 0) * least(greatest(page_size, 1), 50);
$$;

-- ---------------------------------------------------------------------------
-- RPC: search people (as in 003, avatar key + colour instead of the path)
-- ---------------------------------------------------------------------------

create function public.search_people(q text)
returns table (
  id            uuid,
  username      text,
  display_name  text,
  avatar_key    text,
  avatar_color  text,
  recipe_count  bigint
)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id,
         p.username,
         p.display_name,
         p.avatar_key,
         p.avatar_color,
         (select count(*) from public.recipes r
           where r.author_id = p.id and r.status = 'published') as recipe_count
    from public.profiles p
   where nullif(btrim(q), '') is not null
     and (strpos(lower(p.display_name), lower(btrim(q))) > 0
          or strpos(p.username, lower(btrim(q))) > 0)
   order by recipe_count desc, p.display_name, p.username
   limit 10;
$$;

revoke execute on function public.search_recipes(text, text, integer, integer) from public, anon;
revoke execute on function public.search_people(text) from public, anon;
grant execute on function public.search_recipes(text, text, integer, integer) to authenticated;
grant execute on function public.search_people(text) to authenticated;

-- ---------------------------------------------------------------------------
-- RPC: fork a recipe (as in 003, now also copies utensils and icon; same signature,
-- so its grants are kept)
-- ---------------------------------------------------------------------------

create or replace function public.fork_recipe(source_id uuid)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  src public.recipes;
  new_id uuid;
begin
  -- RLS makes this return nothing if the caller can't see the source.
  select * into src from public.recipes where id = source_id;
  if not found then
    raise exception 'recipe not found' using errcode = 'P0002';
  end if;

  insert into public.recipes (
    author_id, parent_recipe_id, title, description, kind, servings,
    utensils, icon, status
  ) values (
    auth.uid(), src.id, src.title, src.description, src.kind, src.servings,
    src.utensils, src.icon, 'draft'
  )
  returning id into new_id;

  insert into public.recipe_ingredients (recipe_id, position, line)
  select new_id, position, line
    from public.recipe_ingredients where recipe_id = src.id;

  insert into public.recipe_steps (recipe_id, position, body)
  select new_id, position, body
    from public.recipe_steps where recipe_id = src.id;

  return new_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- Word filter
--
-- The list lives in its own schema that no API role can use. Words are
-- stored normalised: lower case, no accents, letters a-z only. Matching is on
-- whole words (text is split on anything that is not a-z after folding).
--
-- Deliberately NOT on the list, because they are also ordinary food, kitchen
-- or everyday words (whole-word matching cannot tell the meanings apart):
--   Italian: finocchio (fennel), fava/fave (broad beans), fico/fica/fiche
--     (fig, Tuscan "fica"), passera (plaice), cappella (mushroom cap),
--     patata, salsiccia, banana, melone, noce, uccello, pisello (pea),
--     gnocca (too close to gnocco/gnocchi, voice transcripts could confuse
--     them), troia (sow; also Troy and the Nero di Troia grape), vacca (cow),
--     maiala/porca/porco (pig/pork), cagna (dog), topa (mouse), mona (Mona
--     Lisa), culo (the heel of a loaf is "il culo del pane"), bastardo/a/i/e
--     (Bastardo del Grappa cheese, salsa bastarda), sega (saw), scopare (to
--     sweep), bocchino (mouthpiece), negro/negri (Spanish "negro" = black:
--     arroz negro, frijoles negros), ritardato (delayed). Blasphemies are only
--     listed fused (porcodio, diocane, ...), because "porco", "dio" and
--     "cane" are ordinary words.
--   English: cock (rooster, cock-a-leekie), dick (spotted dick), faggot/fag
--     (faggots: British meatballs; fag: cigarette), tart, knob (knob of
--     butter), prick (prick the potatoes), balls/nuts (rice balls), ass
--     (donkey), pussy (pussycat, pussy willow), tits (birds), bloody (Bloody
--     Mary), screw, shag, ho/hoe, crap/bugger (mild), retard/retarded
--     (retarding dough is a baking technique; also French "en retard"),
--     coon (raccoon), chink (a chink of light), dyke (dike), homo, queer.
-- ---------------------------------------------------------------------------

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table private.banned_words (
  word text primary key check (word ~ '^[a-z]+$')
);

alter table private.banned_words enable row level security;
-- No policies on purpose: only the table owner (via the definer function) reads it.
revoke all on table private.banned_words from public, anon, authenticated;

insert into private.banned_words (word) values
  -- Italian
  ('cazzo'), ('cazzi'), ('cazzata'), ('cazzate'), ('cazzone'), ('cazzona'),
  ('cazzoni'), ('cazzaro'), ('cazzari'),
  ('incazzato'), ('incazzata'), ('incazzati'), ('incazzate'),
  ('minchia'), ('minchie'), ('minchiata'), ('minchiate'), ('minchione'), ('minchioni'),
  ('figa'), ('fighe'), ('fregna'), ('fregne'),
  ('coglione'), ('coglioni'), ('cogliona'), ('coglionata'), ('coglionate'),
  ('rompicoglioni'), ('rompicazzo'),
  ('stronzo'), ('stronza'), ('stronzi'), ('stronze'), ('stronzata'), ('stronzate'),
  ('merda'), ('merde'), ('merdoso'), ('merdosa'), ('merdosi'), ('merdose'),
  ('merdata'), ('merdate'),
  ('cagata'), ('cagate'),
  ('vaffanculo'), ('fanculo'), ('affanculo'),
  ('inculare'), ('inculato'), ('inculata'), ('inculati'), ('inculate'),
  ('puttana'), ('puttane'), ('puttanata'), ('puttanate'), ('puttaniere'),
  ('troione'), ('troiona'), ('troiate'),
  ('mignotta'), ('mignotte'), ('zoccola'), ('zoccole'),
  ('bagascia'), ('bagasce'), ('baldracca'), ('baldracche'),
  ('pompino'), ('pompini'), ('segaiolo'), ('segaioli'),
  ('sborra'), ('sborrata'), ('sborrate'),
  ('fottere'), ('fottiti'), ('fottuto'), ('fottuta'), ('fottuti'), ('fottute'),
  ('frocio'), ('froci'), ('frocia'), ('frocie'),
  ('ricchione'), ('ricchioni'), ('recchione'), ('recchioni'),
  ('culattone'), ('culattoni'),
  ('mongoloide'), ('mongoloidi'),
  ('porcodio'), ('diocane'), ('dioporco'), ('porcamadonna'), ('madonnaputtana'),
  -- English
  ('fuck'), ('fucks'), ('fucked'), ('fucker'), ('fuckers'), ('fucking'), ('fuckin'),
  ('fuckhead'), ('fuckface'), ('motherfucker'), ('motherfuckers'), ('motherfucking'),
  ('shit'), ('shits'), ('shitty'), ('shitting'), ('shithead'), ('shitheads'),
  ('bullshit'), ('horseshit'),
  ('bitch'), ('bitches'), ('bitchy'),
  ('bastard'), ('bastards'),
  ('asshole'), ('assholes'), ('arsehole'), ('arseholes'),
  ('cunt'), ('cunts'),
  ('dickhead'), ('dickheads'),
  ('cocksucker'), ('cocksuckers'),
  ('whore'), ('whores'), ('slut'), ('sluts'), ('slutty'),
  ('twat'), ('twats'), ('wanker'), ('wankers'), ('bollocks'),
  ('piss'), ('pissing'),
  ('dildo'), ('dildos'),
  ('nigger'), ('niggers'), ('nigga'), ('niggas'),
  ('kike'), ('kikes'), ('spic'), ('spics'), ('gook'), ('gooks'),
  ('wetback'), ('wetbacks'), ('paki'), ('pakis'), ('tranny'), ('trannies');

-- Returns the first listed word found in t (normalised form), or null.
-- Normalisation: accents removed, lower case, leetspeak folded
-- (0->o 1->i 3->e 4->a @->a $->s); then whole words only.
-- The two-argument unaccent names its dictionary explicitly because the
-- one-argument form looks it up through search_path, which is empty here.
create function public.find_banned_word(t text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select w.word
    from regexp_split_to_table(
           translate(
             lower(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(t, ''))),
             '0134@$', 'oieaas'),
           '[^a-z]+') with ordinality as tok(token, n)
    join private.banned_words w on w.word = tok.token
   order by tok.n
   limit 1;
$$;

revoke execute on function public.find_banned_word(text) from public, anon;
grant execute on function public.find_banned_word(text) to authenticated;

-- Trigger: checks the columns named in the trigger arguments. On update only
-- columns whose value changed are checked, so older rows can still be edited
-- elsewhere (e.g. publishing, changing the avatar).
create function public.reject_banned_words()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  new_row jsonb := to_jsonb(new);
  old_row jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  col  text;
  val  text;
  hit  text;
begin
  foreach col in array tg_argv loop
    val := new_row ->> col;
    continue when val is null;
    continue when tg_op = 'UPDATE' and val is not distinct from (old_row ->> col);
    hit := public.find_banned_word(val);
    if hit is not null then
      raise exception 'banned_word' using errcode = 'P0001', detail = hit;
    end if;
  end loop;
  return new;
end;
$$;

revoke execute on function public.reject_banned_words() from public, anon, authenticated;

create trigger recipes_word_filter
  before insert or update on public.recipes
  for each row execute function public.reject_banned_words('title', 'description', 'fork_note');

create trigger recipe_ingredients_word_filter
  before insert or update on public.recipe_ingredients
  for each row execute function public.reject_banned_words('line');

create trigger recipe_steps_word_filter
  before insert or update on public.recipe_steps
  for each row execute function public.reject_banned_words('body');

create trigger comments_word_filter
  before insert or update on public.comments
  for each row execute function public.reject_banned_words('body');

create trigger profiles_word_filter
  before insert or update on public.profiles
  for each row execute function public.reject_banned_words('display_name', 'bio');

-- ---------------------------------------------------------------------------
-- New users: as in 001, but a display name taken from the e-mail or invite
-- metadata that trips the word filter falls back to the username (or "Cook"),
-- so accepting an invite never fails because of it.
-- ---------------------------------------------------------------------------

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  base_name text;
  candidate text;
  shown     text;
begin
  base_name := lower(regexp_replace(
    coalesce(new.raw_user_meta_data ->> 'username', split_part(new.email, '@', 1), 'cook'),
    '[^a-zA-Z0-9_]', '', 'g'));
  if char_length(base_name) < 3 then
    base_name := base_name || 'cook';
  end if;
  base_name := left(base_name, 24);

  candidate := base_name;
  while exists (select 1 from public.profiles where username = candidate) loop
    candidate := base_name || '_' || substr(md5(random()::text), 1, 4);
  end loop;

  shown := left(coalesce(new.raw_user_meta_data ->> 'display_name', split_part(new.email, '@', 1), candidate), 60);
  if public.find_banned_word(shown) is not null then
    shown := candidate;
  end if;
  if public.find_banned_word(shown) is not null then
    shown := 'Cook';
  end if;

  insert into public.profiles (id, username, display_name)
  values (new.id, candidate, shown);
  return new;
end;
$$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Feedback: a member writes what they think of the app (from the About page).
-- Write-only for members; read in the dashboard (service role). No word
-- filter: it is private and honest feedback should never be refused.
-- ---------------------------------------------------------------------------
create table public.feedback (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  body       text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now()
);

alter table public.feedback enable row level security;

revoke all on public.feedback from anon, authenticated;
grant insert (body) on public.feedback to authenticated;

create policy "feedback: members send their own"
  on public.feedback for insert to authenticated
  with check (user_id = (select auth.uid()));
