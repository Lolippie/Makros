-- Relecture du 20 décembre 2026.
--
-- 1. Une ligne enfant appartient forcément au même compte que son parent.
--    Les clés étrangères pointaient sur parent(id) seul ; or Postgres
--    vérifie une clé étrangère sans appliquer la RLS : un compte qui
--    connaîtrait l'identifiant d'une ligne d'un autre pouvait y rattacher
--    ses propres lignes, et bloquer ainsi la suppression du compte de
--    l'autre (delete_my_account). Les enfants pointent désormais sur
--    (parent_id, user_id).
-- 2. Courses : un article relié à un aliment a toutes ses valeurs
--    nutritionnelles principales.

do $$
declare
  parent_table text;
  link record;
begin
  foreach parent_table in array array[
    'user_goals', 'meals', 'recipes', 'week_plans', 'planned_days',
    'planned_meals', 'shopping_lists'
  ] loop
    execute format(
      'alter table public.%I add constraint %I unique (id, user_id)',
      parent_table, parent_table || '_id_user_key');
  end loop;

  for link in
    select * from (values
      ('nutrition_transitions', 'user_goal_id', 'user_goals'),
      ('meal_items', 'meal_id', 'meals'),
      ('recipe_ingredients', 'recipe_id', 'recipes'),
      ('recipe_steps', 'recipe_id', 'recipes'),
      ('planned_days', 'week_plan_id', 'week_plans'),
      ('planned_sessions', 'planned_day_id', 'planned_days'),
      ('planned_meal_items', 'planned_meal_id', 'planned_meals'),
      ('shopping_items', 'shopping_list_id', 'shopping_lists')
    ) as t(child, col, parent)
  loop
    -- Nom par défaut de l'ancienne clé étrangère (colonne seule).
    execute format(
      'alter table public.%I drop constraint if exists %I',
      link.child, link.child || '_' || link.col || '_fkey');
    execute format(
      'alter table public.%I add constraint %I
         foreign key (%I, user_id) references public.%I (id, user_id)',
      link.child, link.child || '_' || link.col || '_owner_fkey',
      link.col, link.parent);
  end loop;
end;
$$;

alter table public.shopping_items
  add constraint shopping_items_food_values check (
    food_id is null
    or (protein is not null and carbohydrates is not null and fat is not null)
  );
