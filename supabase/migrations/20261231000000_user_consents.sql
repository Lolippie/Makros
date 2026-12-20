-- Accords datés et versionnés (décisions du 20 décembre 2026). Miroir de
-- Drift (schéma v13).
--
-- Avertissement médical : « les calculs sont des estimations, pas un avis
-- médical ». Sans accord sur la version actuelle du texte, l'app ne
-- calcule aucune cible. text_version : version du texte accepté (version
-- est la colonne de synchronisation). L'accord sur l'envoi des données à
-- l'IA reste sur le téléphone, comme la clé : il n'est pas ici.

create table public.user_consents (
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('medicalDisclaimer')),
  text_version integer not null check (text_version >= 1),
  accepted_at timestamptz not null,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  version integer not null default 1,
  server_updated_at timestamptz not null default now(),
  primary key (user_id, kind)
);

create trigger user_consents_server_updated_at
  before insert or update on public.user_consents
  for each row execute function public.set_server_updated_at();

create index user_consents_sync_cursor
  on public.user_consents (user_id, server_updated_at);

alter table public.user_consents enable row level security;

create policy user_consents_owner on public.user_consents
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
