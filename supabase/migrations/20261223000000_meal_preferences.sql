-- Préférences alimentaires (USR-04, décision du 20 décembre 2026), une
-- ligne par utilisateur. Les listes sont du JSON stocké en texte, comme en
-- local (Drift, schéma v6) : la synchronisation les transporte telles quelles.

create table public.meal_preferences (
  user_id uuid primary key references auth.users (id) on delete cascade,
  diet text not null,
  allergies text not null default '[]',
  exclusions text not null default '[]',
  likes text not null default '[]',
  max_prep_minutes integer check (max_prep_minutes is null or max_prep_minutes > 0),
  equipment text not null default '[]',
  servings_per_meal integer not null default 1 check (servings_per_meal > 0),
  budget text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create trigger meal_preferences_server_updated_at
  before insert or update on public.meal_preferences
  for each row execute function public.set_server_updated_at();

create index meal_preferences_sync_cursor
  on public.meal_preferences (user_id, server_updated_at);

alter table public.meal_preferences enable row level security;

create policy meal_preferences_owner on public.meal_preferences
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
