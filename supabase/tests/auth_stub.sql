-- Imitation minimale du schéma auth de Supabase, pour valider les
-- migrations dans un Postgres nu (CI). Ne JAMAIS appliquer sur Supabase.
create schema if not exists auth;
create table if not exists auth.users (id uuid primary key);

-- auth.uid() lit l'utilisateur simulé dans un paramètre de session.
create or replace function auth.uid() returns uuid
language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin;
  end if;
end;
$$;
grant usage on schema public to authenticated, anon;
