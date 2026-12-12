-- Recipe translations: one saved DeepL translation per recipe and language,
-- so a recipe is translated once and every member reads the same text.
--
-- Only the translate-recipe edge function (service role, which bypasses RLS)
-- writes this table; members can only read it. A row goes away with its recipe.
-- source_fingerprint says which version of the recipe was translated, so a
-- changed recipe is translated again. same_language means the recipe was
-- already in the asked language and the fields are left empty.

create table public.recipe_translations (
  recipe_id          uuid not null references public.recipes (id) on delete cascade,
  language           text not null check (language in ('it','en','es','fr')),
  source_fingerprint text not null,
  source_language    text not null check (source_language in ('it','en','es','fr')),
  same_language      boolean not null default false,
  description        text,
  fork_note          text,
  ingredients        text[] not null default '{}',
  steps              text[] not null default '{}',
  created_at         timestamptz not null default now(),
  primary key (recipe_id, language)
);

alter table public.recipe_translations enable row level security;

revoke all on public.recipe_translations from public, anon, authenticated;
grant select on public.recipe_translations to authenticated;

create policy "recipe_translations: members can read"
  on public.recipe_translations for select to authenticated
  using (true);
