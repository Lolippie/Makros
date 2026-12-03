-- Makros : schéma distant (Supabase / Postgres), miroir de la base locale
-- Drift (packages/data). Hors ligne d'abord : le téléphone écrit en local
-- puis synchronise ; le Web lit directement ces tables.
--
-- Conventions :
-- - identifiants générés côté client (texte, UUID) ;
-- - user_id sur CHAQUE table (y compris les enfants) pour une RLS simple ;
-- - deleted_at : suppression logique propagée par la synchronisation ;
-- - version / updated_at : version et horodatage de l'écriture côté client
--   (dernière écriture gagnante) ;
-- - server_updated_at : posé par trigger, sert de curseur de synchronisation
--   (les horloges des appareils ne sont pas fiables).

create or replace function public.set_server_updated_at()
returns trigger language plpgsql as $$
begin
  new.server_updated_at := now();
  return new;
end;
$$;

-- Colonnes communes ajoutées à chaque table.
-- (répétées explicitement pour rester lisibles dans l'éditeur Supabase)

create table public.user_profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  birth_date date not null,
  height_cm double precision not null check (height_cm > 0),
  gender text not null,
  activity_level text not null,
  first_name text,
  last_name text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create table public.user_goals (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  type text not null,
  target_weight double precision,
  target_body_fat_percentage double precision,
  target_body_fat_measurement_method text,
  target_weight_achieved boolean not null default false,
  target_body_fat_percentage_achieved boolean not null default false,
  target_weight_achieved_at date,
  target_body_fat_percentage_achieved_at date,
  start_date date not null,
  end_date date,
  calorie_adjustment_percentage double precision,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create table public.nutrition_transitions (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  user_goal_id text not null references public.user_goals (id),
  starting_calories double precision not null,
  target_calories double precision not null,
  step_calories double precision not null,
  step_duration_days integer not null,
  start_date date not null,
  status text not null,
  completed_at date,
  cancelled_at date,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create table public.weight_entries (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  weight_kg double precision not null check (weight_kg > 0),
  measured_at timestamptz not null,
  notes text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create table public.body_fat_entries (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  percentage double precision not null check (percentage > 0 and percentage < 100),
  measured_at timestamptz not null,
  measurement_method text,
  notes text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create table public.muscle_mass_entries (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  percentage double precision not null,
  measured_at timestamptz not null,
  measurement_method text,
  notes text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

-- Seuls les aliments personnels sont synchronisés ; le cache
-- Open Food Facts reste local à chaque appareil.
create table public.foods (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null,
  barcode text,
  image_url text,
  nutrition_basis text not null,
  serving_size double precision,
  food_category text,
  source text not null default 'manual',
  calories double precision not null,
  protein double precision not null,
  carbohydrates double precision not null,
  fat double precision not null,
  fiber double precision,
  sugars double precision,
  saturated_fat double precision,
  salt double precision,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create table public.meals (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  date date not null,
  type text not null,
  recipe_id text,
  name text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create table public.meal_items (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  meal_id text not null references public.meals (id),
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

create table public.recipes (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null,
  description text,
  servings integer not null default 1 check (servings > 0),
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create table public.recipe_ingredients (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  recipe_id text not null references public.recipes (id),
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

create table public.recipe_steps (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  recipe_id text not null references public.recipes (id),
  position integer not null,
  description text not null,
  duration_minutes integer,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create table public.week_plans (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  week_start date not null,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  unique (user_id, week_start)
);

create table public.planned_days (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  week_plan_id text not null references public.week_plans (id),
  date date not null,
  notes text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  unique (week_plan_id, date)
);

create table public.planned_sessions (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  planned_day_id text not null references public.planned_days (id),
  position integer not null,
  sport_type text not null,
  intensity text not null,
  duration_minutes integer not null check (duration_minutes > 0),
  name text,
  notes text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create table public.daily_validations (
  user_id uuid not null references auth.users (id) on delete cascade,
  date date not null,
  manually_validated boolean not null default false,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  primary key (user_id, date)
);

-- Trigger de curseur, index de synchronisation et RLS sur chaque table :
-- un utilisateur ne lit et n'écrit que ses propres lignes.
do $$
declare
  t text;
begin
  foreach t in array array[
    'user_profiles', 'user_goals', 'nutrition_transitions',
    'weight_entries', 'body_fat_entries', 'muscle_mass_entries', 'foods',
    'meals', 'meal_items', 'recipes', 'recipe_ingredients', 'recipe_steps',
    'week_plans', 'planned_days', 'planned_sessions', 'daily_validations'
  ] loop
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

create index meals_by_user_date on public.meals (user_id, date);
create index weight_by_user_date on public.weight_entries (user_id, measured_at);
