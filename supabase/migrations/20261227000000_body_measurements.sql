-- Corps (BODY-03, BODY-08, décisions du 20 décembre 2026). Miroir de
-- Drift (schéma v9).
--
-- 1. Masse musculaire en % ou en kg, telle qu'affichée par la balance,
--    jamais convertie. La table n'avait encore jamais reçu de données.
-- 2. Mensurations : une ligne par tour mesuré, en cm.

alter table public.muscle_mass_entries rename column percentage to value;
alter table public.muscle_mass_entries
  add column unit text not null default 'percent',
  add constraint muscle_mass_entries_unit check (unit in ('percent', 'kilogram')),
  add constraint muscle_mass_entries_value check (
    value > 0 and value < case unit when 'percent' then 100 else 300 end
  );

create table public.body_measurements (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  type text not null check (type in (
    'waist', 'hips', 'chest', 'neck', 'arm', 'forearm', 'thigh', 'calf'
  )),
  centimeters double precision not null
    check (centimeters > 0 and centimeters <= 300),
  measured_at timestamptz not null,
  notes text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now()
);

create trigger body_measurements_server_updated_at
  before insert or update on public.body_measurements
  for each row execute function public.set_server_updated_at();

create index body_measurements_sync_cursor
  on public.body_measurements (user_id, server_updated_at);

create index body_measurements_by_user_type
  on public.body_measurements (user_id, type, measured_at);

alter table public.body_measurements enable row level security;

create policy body_measurements_owner on public.body_measurements
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
