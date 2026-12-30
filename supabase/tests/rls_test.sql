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

-- Cibles figées : isolation et cohérence faisabilité / macros.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.daily_target_snapshots
  (user_id, date, feasibility, calories_kcal, protein, carbohydrates, fat,
   reference_calories_kcal, exercise_calories_kcal, calculation_version,
   computed_at, created_at, updated_at)
values ('11111111-1111-1111-1111-111111111111', '2026-12-04', 'valid', 2000,
  130, 220, 60, 1900, 300, 'v1', now(), now(), now());

do $$
begin
  begin
    insert into public.daily_target_snapshots
      (user_id, date, feasibility, calories_kcal, protein, carbohydrates, fat,
       reference_calories_kcal, exercise_calories_kcal, calculation_version,
       computed_at, created_at, updated_at)
    values ('11111111-1111-1111-1111-111111111111', '2026-12-05', 'invalid',
      900, 130, 220, 60, 900, 0, 'v1', now(), now(), now());
    raise exception 'Contrainte : jour invalide avec macros accepté';
  exception when check_violation then
    null; -- attendu
  end;
end;
$$;

select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.daily_target_snapshots) <> 0 then
    raise exception 'RLS : cibles d''un autre utilisateur visibles';
  end if;
end;
$$;

-- Repas prévus : isolation et cohérence recette / portions.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.planned_meals
  (id, user_id, date, type, recipe_id, recipe_servings, created_at, updated_at)
values ('p1', '11111111-1111-1111-1111-111111111111', '2026-12-22', 'lunch',
  'r1', 1.5, now(), now());

do $$
begin
  begin
    insert into public.planned_meals
      (id, user_id, date, type, recipe_id, created_at, updated_at)
    values ('p2', '11111111-1111-1111-1111-111111111111', '2026-12-22',
      'dinner', 'r1', now(), now());
    raise exception 'Contrainte : recette sans portions acceptée';
  exception when check_violation then
    null; -- attendu
  end;
end;
$$;

select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.planned_meals) <> 0 then
    raise exception 'RLS : repas prévus d''un autre utilisateur visibles';
  end if;
end;
$$;

-- Enfant rattaché au parent d'un autre compte : refusé (clé composite).
do $$
begin
  begin
    insert into public.planned_meal_items
      (id, user_id, planned_meal_id, position, food_id, food_name,
       nutrition_basis, calories, protein, carbohydrates, fat, quantity, unit,
       created_at, updated_at)
    values ('pi-intrus', '22222222-2222-2222-2222-222222222222', 'p1', 0,
      'rice', 'Riz', 'per100g', 130, 2.7, 28, 0.3, 100, 'gram', now(), now());
    raise exception 'Clé étrangère : enfant rattaché au repas d''un autre';
  exception when foreign_key_violation then
    null; -- attendu
  end;
end;
$$;

-- Garde-manger : isolation et quantité positive.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.pantry_items
  (user_id, food_id, food_name, nutrition_basis, calories, protein,
   carbohydrates, fat, unit, available_quantity, created_at, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'rice', 'Riz', 'per100g',
  130, 2.7, 28, 0.3, 'gram', 500, now(), now());

do $$
begin
  begin
    insert into public.pantry_items
      (user_id, food_id, food_name, nutrition_basis, calories, protein,
       carbohydrates, fat, unit, available_quantity, created_at, updated_at)
    values ('11111111-1111-1111-1111-111111111111', 'oil', 'Huile',
      'per100g', 884, 0, 0, 100, 'gram', -1, now(), now());
    raise exception 'Contrainte : quantité négative acceptée';
  exception when check_violation then
    null; -- attendu
  end;
end;
$$;

select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.pantry_items) <> 0 then
    raise exception 'RLS : garde-manger d''un autre utilisateur visible';
  end if;
end;
$$;

-- Préférences : isolation.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.meal_preferences
  (user_id, diet, allergies, created_at, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'vegetarian',
  '["arachide"]', now(), now());

select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.meal_preferences) <> 0 then
    raise exception 'RLS : préférences d''un autre utilisateur visibles';
  end if;
end;
$$;

-- Courses : isolation, quantité et unité ensemble.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.shopping_lists (id, user_id, name, created_at, updated_at)
values ('l1', '11111111-1111-1111-1111-111111111111', 'Semaine', now(), now());
insert into public.shopping_items
  (id, user_id, shopping_list_id, position, name, nutrition_basis, status,
   created_at, updated_at)
values ('si1', '11111111-1111-1111-1111-111111111111', 'l1', 0, 'Sel',
  'per100g', 'toBuy', now(), now());

do $$
begin
  begin
    insert into public.shopping_items
      (id, user_id, shopping_list_id, position, name, nutrition_basis,
       quantity, status, created_at, updated_at)
    values ('si2', '11111111-1111-1111-1111-111111111111', 'l1', 1, 'Riz',
      'per100g', 500, 'toBuy', now(), now());
    raise exception 'Contrainte : quantité sans unité acceptée';
  exception when check_violation then
    null; -- attendu
  end;
end;
$$;

do $$
begin
  begin
    insert into public.shopping_items
      (id, user_id, shopping_list_id, position, food_id, name,
       nutrition_basis, calories, status, created_at, updated_at)
    values ('si3', '11111111-1111-1111-1111-111111111111', 'l1', 2, 'rice',
      'Riz', 'per100g', 130, 'toBuy', now(), now());
    raise exception 'Contrainte : aliment sans protéines accepté';
  exception when check_violation then
    null; -- attendu
  end;
end;
$$;

select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.shopping_lists) <> 0
     or (select count(*) from public.shopping_items) <> 0 then
    raise exception 'RLS : courses d''un autre utilisateur visibles';
  end if;
end;
$$;

-- Favoris : isolation.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.favorite_foods
  (user_id, food_id, food_name, nutrition_basis, calories, protein,
   carbohydrates, fat, created_at, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'skyr', 'Skyr', 'per100g',
  63, 11, 4, 0.2, now(), now());
insert into public.favorite_recipes (user_id, recipe_id, created_at, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'r1', now(), now());

select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.favorite_foods) <> 0
     or (select count(*) from public.favorite_recipes) <> 0 then
    raise exception 'RLS : favoris d''un autre utilisateur visibles';
  end if;
end;
$$;

-- Corps : masse musculaire bornée selon l'unité, mensurations isolées.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.muscle_mass_entries
  (id, user_id, value, unit, measured_at, created_at, updated_at)
values ('mm1', '11111111-1111-1111-1111-111111111111', 32.5, 'kilogram',
  now(), now(), now());
insert into public.body_measurements
  (id, user_id, type, centimeters, measured_at, created_at, updated_at)
values ('bm1', '11111111-1111-1111-1111-111111111111', 'waist', 80, now(),
  now(), now());

do $$
begin
  begin
    insert into public.muscle_mass_entries
      (id, user_id, value, unit, measured_at, created_at, updated_at)
    values ('mm2', '11111111-1111-1111-1111-111111111111', 120, 'percent',
      now(), now(), now());
    raise exception 'Contrainte : 120 %% de masse musculaire accepté';
  exception when check_violation then
    null; -- attendu
  end;
end;
$$;

select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.body_measurements) <> 0 then
    raise exception 'RLS : mensurations d''un autre utilisateur visibles';
  end if;
end;
$$;

-- Suivi des charges : séances et séries isolées, série liée au compte de
-- sa séance.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.workouts (id, user_id, date, created_at, updated_at)
values ('wo1', '11111111-1111-1111-1111-111111111111', current_date, now(),
  now());
insert into public.workout_sets
  (id, user_id, workout_id, position, exercise, reps, weight_kg, created_at,
   updated_at)
values ('ws1', '11111111-1111-1111-1111-111111111111', 'wo1', 0, 'Squat', 5,
  100, now(), now());

do $$
begin
  begin
    insert into public.workout_sets
      (id, user_id, workout_id, position, exercise, reps, weight_kg,
       created_at, updated_at)
    values ('ws2', '11111111-1111-1111-1111-111111111111', 'wo1', 1, 'Squat',
      0, 100, now(), now());
    raise exception 'Contrainte : série à 0 répétition acceptée';
  exception when check_violation then
    null; -- attendu
  end;
end;
$$;

select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.workouts) <> 0
     or (select count(*) from public.workout_sets) <> 0 then
    raise exception 'RLS : séances d''un autre utilisateur visibles';
  end if;
  begin
    insert into public.workout_sets
      (id, user_id, workout_id, position, exercise, reps, weight_kg,
       created_at, updated_at)
    values ('ws3', '22222222-2222-2222-2222-222222222222', 'wo1', 0, 'Squat',
      5, 100, now(), now());
    raise exception 'Série rattachée à la séance d''un autre compte';
  exception when foreign_key_violation then
    null; -- attendu
  end;
end;
$$;

-- Accords : isolés par utilisateur, version du texte au moins 1.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.user_consents
  (user_id, kind, text_version, accepted_at, created_at, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'medicalDisclaimer', 1,
  now(), now(), now());

do $$
begin
  begin
    insert into public.user_consents
      (user_id, kind, text_version, accepted_at, created_at, updated_at)
    values ('11111111-1111-1111-1111-111111111111', 'autre', 1, now(),
      now(), now());
    raise exception 'Contrainte : type d''accord inconnu accepté';
  exception when check_violation then
    null; -- attendu
  end;
end;
$$;

select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.user_consents) <> 0 then
    raise exception 'RLS : accords d''un autre utilisateur visibles';
  end if;
end;
$$;

-- Réglages d'exercice : isolés par utilisateur, courbe connue.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
insert into public.exercise_settings
  (user_id, exercise_key, exercise, rest_seconds, created_at, updated_at)
values
  ('11111111-1111-1111-1111-111111111111', '', null, 90, now(), now()),
  ('11111111-1111-1111-1111-111111111111', 'squat', 'Squat', 180, now(), now());

do $$
begin
  begin
    insert into public.exercise_settings
      (user_id, exercise_key, exercise, metric, created_at, updated_at)
    values ('11111111-1111-1111-1111-111111111111', 'dips', 'Dips',
      'autre', now(), now());
    raise exception 'Contrainte : courbe inconnue acceptée';
  exception when check_violation then
    null; -- attendu
  end;
end;
$$;

select set_config('request.jwt.claim.sub',
  '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  if (select count(*) from public.exercise_settings) <> 0 then
    raise exception 'RLS : réglages d''un autre utilisateur visibles';
  end if;
end;
$$;

-- Fonctions avec un chemin de recherche figé (relecture sécurité).
do $$
begin
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in ('set_server_updated_at', 'delete_my_account')
      and not coalesce(p.proconfig, '{}') @> array['search_path=""']
  ) then
    raise exception 'Fonction publique sans search_path figé';
  end if;
end;
$$;

-- Suppression du compte (F12).
-- Utilisateur 2 : une pesée, qui doit survivre à la suppression du compte 1.
insert into public.weight_entries
  (id, user_id, weight_kg, measured_at, created_at, updated_at)
values ('w3', '22222222-2222-2222-2222-222222222222', 60,
  now(), now(), now());

-- Sans utilisateur authentifié : refusé.
select set_config('request.jwt.claim.sub', '', false);
do $$
begin
  begin
    perform public.delete_my_account();
    raise exception 'delete_my_account accepté sans authentification';
  exception when insufficient_privilege then
    null; -- attendu
  end;
end;
$$;

-- Utilisateur 1 supprime son compte.
select set_config('request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111', false);
select public.delete_my_account();

reset role;

-- Rôle anon : pas le droit d'exécuter la fonction.
set role anon;
do $$
begin
  begin
    perform public.delete_my_account();
    raise exception 'delete_my_account exécutable par anon';
  exception when insufficient_privilege then
    null; -- attendu
  end;
end;
$$;
reset role;

do $$
begin
  if exists (select 1 from auth.users
             where id = '11111111-1111-1111-1111-111111111111') then
    raise exception 'Compte 1 non supprimé';
  end if;
  if exists (select 1 from public.weight_entries
             where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.daily_target_snapshots
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.planned_meals
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.pantry_items
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.body_measurements
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.favorite_foods
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.favorite_recipes
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.shopping_lists
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.shopping_items
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.meal_preferences
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.workouts
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.workout_sets
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.exercise_settings
                where user_id = '11111111-1111-1111-1111-111111111111')
     or exists (select 1 from public.user_consents
                where user_id = '11111111-1111-1111-1111-111111111111') then
    raise exception 'Données du compte 1 non supprimées (cascade)';
  end if;
  if not exists (select 1 from auth.users
                 where id = '22222222-2222-2222-2222-222222222222')
     or not exists (select 1 from public.weight_entries where id = 'w3') then
    raise exception 'Suppression du compte 1 : compte 2 touché';
  end if;
end;
$$;

select 'RLS OK' as result;
