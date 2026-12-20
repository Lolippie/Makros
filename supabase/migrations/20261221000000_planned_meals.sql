-- Repas prévus (MEAL-06, décision du 20 décembre 2026) : date + type de
-- repas, recette et/ou aliments libres, lien vers le repas du journal créé
-- par « marquer comme mangé ». Miroir des tables locales Drift (schéma v4).

create table public.planned_meals (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  date date not null,
  type text not null,
  name text,
  recipe_id text,
  recipe_servings double precision,
  eaten_meal_id text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  check ((recipe_id is null) = (recipe_servings is null)),
  check (recipe_servings is null or recipe_servings > 0)
);

create table public.planned_meal_items (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  planned_meal_id text not null references public.planned_meals (id),
  position integer not null,
  food_id text not null,
  food_name text not null,
  nutrition_basis text not null,
  calories double precision not null,
  protein double precision not null,
  carbohydrates double precision not null,
  fat double precision not null,
  fiber double precision,
  quantity double precision not null,
  unit text not null,
  serving_size double precision,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

do $$
declare
  t text;
begin
  foreach t in array array['planned_meals', 'planned_meal_items'] loop
    execute format(
      'create trigger %I before insert or update on public.%I
         for each row execute function public.set_server_updated_at()',
      t || '_server_updated_at', t);
    execute format(
      'create index %I on public.%I (user_id, server_updated_at)',
      t || '_sync_cursor', t);
    execute format('alter table public.%I enable row level security', t);
    execute format(
      'create policy %I on public.%I for all to authenticated
         using (user_id = auth.uid()) with check (user_id = auth.uid())',
      t || '_owner', t);
  end loop;
end;
$$;

create index planned_meals_by_user_date on public.planned_meals (user_id, date);
