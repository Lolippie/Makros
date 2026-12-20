-- Garde-manger (décision du 20 décembre 2026) : aliments disponibles,
-- quantité facultative jamais décomptée, valeurs nutritionnelles figées.
-- Clé (user_id, food_id) : un aliment au plus par utilisateur, même ajouté
-- sur deux appareils. Miroir de la table locale Drift (schéma v5).

create table public.pantry_items (
  user_id uuid not null references auth.users (id) on delete cascade,
  food_id text not null,
  food_name text not null,
  nutrition_basis text not null,
  calories double precision not null,
  protein double precision not null,
  carbohydrates double precision not null,
  fat double precision not null,
  fiber double precision,
  serving_size double precision,
  unit text not null,
  available_quantity double precision
    check (available_quantity is null or available_quantity >= 0),
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  primary key (user_id, food_id)
);

create trigger pantry_items_server_updated_at
  before insert or update on public.pantry_items
  for each row execute function public.set_server_updated_at();

create index pantry_items_sync_cursor
  on public.pantry_items (user_id, server_updated_at);

alter table public.pantry_items enable row level security;

create policy pantry_items_owner on public.pantry_items
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
