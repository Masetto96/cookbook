-- Answer a member's data request: everything we keep about one person, as one
-- JSON document (GDPR access and portability requests). Send it to them as a
-- .json file after checking the request really comes from that person.
--
-- READ-ONLY: a single select. It creates nothing and changes nothing.
--
-- How to run it
--   Supabase dashboard (production project) > SQL editor: paste this file,
--   change the email on the line marked  <-- EDIT, press Run. The result is
--   one row with one column, "member_data"; copy the cell or use the
--   dashboard's "Download as JSON".
--   From psql: the same, edit that line first. (There is deliberately no
--   \set variable: the dashboard editor doesn't understand psql commands.)
--   For example:
--     sed "s/someone@example.com/alice@example.com/" supabase/snippets/export_member.sql | psql -At -d "$DB"
--
-- If no member has that email, it still returns one row, with member_data
-- null. (Matching ignores case and surrounding spaces.)
--
-- What it contains, and where each part comes from
--   account         email, created_at, last_sign_in_at (auth.users)
--   profile         public.profiles: name, username, bio, avatar, tastes, ...
--   hidden_profile  private.hidden_profiles: the name and bio kept aside while
--                   the profile is hidden by moderation (null if not hidden)
--   sessions        auth.sessions: created_at / updated_at per sign-in
--   recipes         public.recipes, each with ingredients, steps and
--                   translations (public.recipe_translations: machine
--                   translations of their own recipes)
--   comments, following and followers (public.follows), favorites, cooked_it,
--   feedback, reports (public.reports and public.recipe_reports made by them),
--   photos (names of their files in the storage bucket)
--
-- Left out on purpose
--   auth.users password hash, tokens, auth.sessions IP / user agent: security
--     data, not something we use or need to hand over.
--   private.chosen_passwords: only says when they set a password (bookkeeping).
--   public.reports.token: a secret link key for the moderator, not their data.
--   Collections: that feature was removed (migration 3); the tables are gone.
--   private.banned_words: the word filter, nobody's data.
--   private.allowed_emails: only holds their email, which is in "account".
--   Other people's comments on their recipes, and other people's variations of
--     them: those belong to the other people.
--   Reports others made about them: not exported (they'd reveal the reporter).
--   The photo files themselves: only their names are listed; download them
--     from the dashboard's Storage (folder named after the profile id).

with params as (
  select 'someone@example.com'::text as email         -- <-- EDIT
),
u as (
  select au.*
  from auth.users au, params
  where lower(btrim(au.email)) = lower(btrim(params.email))
  limit 1
)
select (
  select jsonb_build_object(
    'exported_at', now(),
    'account', jsonb_build_object(
      'id',              u.id,
      'email',           u.email,
      'created_at',      u.created_at,
      'last_sign_in_at', u.last_sign_in_at),
    'profile',        (select to_jsonb(p) from public.profiles p where p.id = u.id),
    'hidden_profile', (select to_jsonb(h) from private.hidden_profiles h where h.id = u.id),
    'sessions', coalesce((
      select jsonb_agg(jsonb_build_object('created_at', s.created_at,
                                          'updated_at', s.updated_at)
                       order by s.created_at)
      from auth.sessions s where s.user_id = u.id), '[]'),
    'recipes', coalesce((
      select jsonb_agg(to_jsonb(r) || jsonb_build_object(
        'ingredients', coalesce((select jsonb_agg(to_jsonb(i) order by i.position)
                                 from public.recipe_ingredients i where i.recipe_id = r.id), '[]'),
        'steps',       coalesce((select jsonb_agg(to_jsonb(st) order by st.position)
                                 from public.recipe_steps st where st.recipe_id = r.id), '[]'),
        'translations', coalesce((select jsonb_agg(to_jsonb(t) order by t.language)
                                  from public.recipe_translations t where t.recipe_id = r.id), '[]'))
        order by r.created_at)
      from public.recipes r where r.author_id = u.id), '[]'),
    'comments', coalesce((
      select jsonb_agg(to_jsonb(c) order by c.created_at)
      from public.comments c where c.author_id = u.id), '[]'),
    'following', coalesce((
      select jsonb_agg(to_jsonb(f) order by f.created_at)
      from public.follows f where f.follower_id = u.id), '[]'),
    'followers', coalesce((
      select jsonb_agg(to_jsonb(f) order by f.created_at)
      from public.follows f where f.followee_id = u.id), '[]'),
    'favorites', coalesce((
      select jsonb_agg(to_jsonb(f) order by f.created_at)
      from public.favorites f where f.user_id = u.id), '[]'),
    'cooked_it', coalesce((
      select jsonb_agg(to_jsonb(c) order by c.created_at)
      from public.cooked_it c where c.user_id = u.id), '[]'),
    'feedback', coalesce((
      select jsonb_agg(to_jsonb(f) order by f.created_at)
      from public.feedback f where f.user_id = u.id), '[]'),
    'reports', coalesce((
      select jsonb_agg(x.j order by x.created_at) from (
        select to_jsonb(r) - 'token' as j, r.created_at
          from public.reports r where r.reporter_id = u.id
        union all
        select to_jsonb(rr) || jsonb_build_object('kind', 'recipe'), rr.created_at
          from public.recipe_reports rr where rr.reporter_id = u.id
      ) x), '[]'),
    'photos', coalesce((
      select jsonb_agg(o.name order by o.name)
      from storage.objects o where o.name like u.id::text || '/%'), '[]')
  )
  from u
) as member_data;
