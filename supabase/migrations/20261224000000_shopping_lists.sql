-- Listes de courses (SHOP-01/02, décisions du 20 décembre 2026) : liste
-- manuelle ou générée depuis les repas prévus d'une période ; articles
-- reliés à un aliment (valeurs figées) ou libres ; magasin en libellé
-- libre ; « ranger les courses » horodaté. Miroir de Drift (schéma v7).

create table public.shopping_lists (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  description text,
  from_date date,
  to_date date,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  check ((from_date is null) = (to_date is null)),
  check (to_date is null or to_date >= from_date)
);

create table public.shopping_items (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  shopping_list_id text not null references public.shopping_lists (id),
  position integer not null,
  food_id text,
  name text not null check (length(trim(name)) > 0),
  nutrition_basis text not null,
  calories double precision,
  protein double precision,
  carbohydrates double precision,
  fat double precision,
  fiber double precision,
  serving_size double precision check (serving_size is null or serving_size > 0),
  quantity double precision check (quantity is null or quantity > 0),
  unit text,
  store text,
  status text not null,
  added_to_pantry_at timestamptz,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  check ((quantity is null) = (unit is null)),
  check ((food_id is null) = (calories is null)),
  check (added_to_pantry_at is null or status = 'purchased')
);

do $$
declare
  t text;
begin
  foreach t in array array['shopping_lists', 'shopping_items'] loop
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
