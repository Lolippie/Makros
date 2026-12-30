-- Réglages du suivi des charges (décisions du 30 décembre 2026). Miroir de
-- Drift (schéma v15).
--
-- Une ligne par compte et exercice (exercise_key : nom en minuscules, vide
-- pour les réglages généraux). Un champ null hérite du réglage général, puis
-- des valeurs par défaut de l'app.

create table public.exercise_settings (
  user_id uuid not null references auth.users (id) on delete cascade,
  exercise_key text not null check (length(exercise_key) <= 100),
  exercise text
    check (length(trim(exercise)) > 0 and length(exercise) <= 100),
  rest_seconds integer check (rest_seconds between 5 and 3600),
  best_period_days integer check (best_period_days between 1 and 3650),
  metric text
    check (metric in ('weight', 'reps', 'volume', 'estimatedMax')),
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  primary key (user_id, exercise_key),
  -- Clé vide : réglages généraux, sans nom d'exercice.
  constraint exercise_settings_general check
    ((exercise_key = '') = (exercise is null))
);

create trigger exercise_settings_server_updated_at
  before insert or update on public.exercise_settings
  for each row execute function public.set_server_updated_at();

create index exercise_settings_sync_cursor
  on public.exercise_settings (user_id, server_updated_at);

alter table public.exercise_settings enable row level security;

create policy exercise_settings_owner on public.exercise_settings
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
