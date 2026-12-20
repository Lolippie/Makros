-- Suivi des charges en musculation (décisions du 20 décembre 2026).
-- Miroir de Drift (schéma v12).
--
-- Une séance réalisée, rattachée ou non à la séance prévue du jour
-- (planned_session_id : simple référence, sans clé étrangère, le planning
-- pouvant être remplacé), et ses séries : exercice, répétitions, charge en
-- kg (0 au poids du corps), ressenti facultatif (RPE de 1 à 10).

create table public.workouts (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  date date not null,
  planned_session_id text,
  name text,
  notes text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  constraint workouts_id_user_key unique (id, user_id)
);

create table public.workout_sets (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  workout_id text not null,
  position integer not null,
  exercise text not null
    check (length(trim(exercise)) > 0 and length(exercise) <= 100),
  reps integer not null check (reps between 1 and 1000),
  weight_kg double precision not null check (weight_kg between 0 and 1000),
  rpe double precision check (rpe is null or rpe between 1 and 10),
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  -- Une série appartient au même compte que sa séance.
  constraint workout_sets_workout_id_owner_fkey
    foreign key (workout_id, user_id) references public.workouts (id, user_id)
);

create index workouts_by_user_date on public.workouts (user_id, date);

do $$
declare
  t text;
begin
  foreach t in array array['workouts', 'workout_sets'] loop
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
