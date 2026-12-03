-- Vérifie l'isolation par utilisateur (RLS) et le curseur de synchro.
-- Exécuté par la CI après auth_stub.sql et les migrations ; toute
-- assertion fausse lève une exception (psql -v ON_ERROR_STOP=1).
grant select, insert, update, delete on all tables in schema public
  to authenticated;

insert into auth.users (id) values
  ('11111111-1111-1111-1111-111111111111'),
  ('22222222-2222-2222-2222-222222222222');

set role authenticated;

-- Utilisateur 1 : écrit une pesée.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.weight_entries
  (id, user_id, weight_kg, measured_at, created_at, updated_at)
values ('w1', '11111111-1111-1111-1111-111111111111', 70,
  now(), now(), now());

do $$
begin
  if (select server_updated_at from public.weight_entries where id = 'w1')
     is null then
    raise exception 'server_updated_at non posé par le trigger';
  end if;
end;
$$;

-- Utilisateur 1 ne peut pas écrire au nom de l'utilisateur 2.
do $$
begin
  begin
    insert into public.weight_entries
      (id, user_id, weight_kg, measured_at, created_at, updated_at)
    values ('w2', '22222222-2222-2222-2222-222222222222', 70,
      now(), now(), now());
    raise exception 'RLS : écriture pour un autre utilisateur acceptée';
  exception when insufficient_privilege then
    null; -- attendu
  end;
end;
$$;

-- Utilisateur 2 ne voit pas les données de l'utilisateur 1.
select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.weight_entries) <> 0 then
    raise exception 'RLS : lecture des données d''un autre utilisateur';
  end if;
end;
$$;

-- Sans utilisateur authentifié : rien n'est visible.
select set_config('request.jwt.claim.sub', '', false);
do $$
begin
  if (select count(*) from public.weight_entries) <> 0 then
    raise exception 'RLS : lecture sans authentification';
  end if;
end;
$$;

reset role;
select 'RLS OK' as result;
