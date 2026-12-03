-- Cibles du jour figées (décision du 3 décembre 2026) : la cible d'un jour
-- est enregistrée à la planification et figée dès que le jour commence.
-- Miroir de la table locale Drift (schéma v3).

create table public.daily_target_snapshots (
  user_id uuid not null references auth.users (id) on delete cascade,
  date date not null,
  feasibility text not null check (feasibility in ('valid', 'warning', 'invalid')),
  calories_kcal double precision not null,
  -- Macros nulles pour un jour invalide (règle A2).
  protein double precision,
  carbohydrates double precision,
  fat double precision,
  fiber double precision,
  reference_calories_kcal double precision not null,
  exercise_calories_kcal double precision not null,
  calculation_version text not null,
  computed_at timestamptz not null,
  goal_id text,
  week_plan_id text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  primary key (user_id, date),
  check (
    (feasibility = 'invalid') =
    (protein is null and carbohydrates is null and fat is null)
  )
);

create trigger daily_target_snapshots_server_updated_at
  before insert or update on public.daily_target_snapshots
  for each row execute function public.set_server_updated_at();

create index daily_target_snapshots_sync_cursor
  on public.daily_target_snapshots (user_id, server_updated_at);

alter table public.daily_target_snapshots enable row level security;

create policy daily_target_snapshots_owner on public.daily_target_snapshots
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
