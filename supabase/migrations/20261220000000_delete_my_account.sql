-- Droit à l'effacement (F12, décision du 20 décembre 2026) : un utilisateur
-- connecté supprime son propre compte. Toutes les tables publiques sont en
-- « on delete cascade » sur auth.users : ses données partent avec lui.
-- security definer : la fonction s'exécute avec les droits de son
-- propriétaire, mais ne touche que la ligne auth.uid(). L'app n'a donc
-- jamais besoin de la clé service_role.

create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Utilisateur non authentifié' using errcode = '42501';
  end if;
  delete from auth.users where id = uid;
end;
$$;

revoke all on function public.delete_my_account() from public;
revoke all on function public.delete_my_account() from anon;
grant execute on function public.delete_my_account() to authenticated;
