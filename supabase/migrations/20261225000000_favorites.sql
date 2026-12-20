-- Favoris (FOOD-04, MEAL-04, décisions du 20 décembre 2026) : aliments
-- avec copie figée de la fiche (le cache Open Food Facts n'est pas
-- synchronisé), recettes en simple marque. Miroir de Drift (schéma v8).

create table public.favorite_foods (
  user_id uuid not null references auth.users (id) on delete cascade,
  food_id text not null,
  food_name text not null check (length(trim(food_name)) > 0),
  nutrition_basis text not null,
  calories double precision not null,
  protein double precision not null,
  carbohydrates double precision not null,
  fat double precision not null,
  fiber double precision,
  serving_size double precision check (serving_size is null or serving_size > 0),
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  primary key (user_id, food_id)
);

create table public.favorite_recipes (
  user_id uuid not null references auth.users (id) on delete cascade,
  recipe_id text not null,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  primary key (user_id, recipe_id)
);

do $$
declare
  t text;
begin
  foreach t in array array['favorite_foods', 'favorite_recipes'] loop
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
