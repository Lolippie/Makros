-- Repères secondaires du tableau de bord (U15, décisions du 20 décembre
-- 2026). Miroir de Drift (schéma v14).
--
-- Sucres, graisses saturées et sel pour 100, figés dans les ingrédients
-- comme les macros : un repas garde les valeurs du jour où il a été saisi.
-- Nullables (étiquettes incomplètes), sans contrainte, comme les fibres.

alter table public.meal_items
  add column sugars double precision,
  add column saturated_fat double precision,
  add column salt double precision;

alter table public.recipe_ingredients
  add column sugars double precision,
  add column saturated_fat double precision,
  add column salt double precision;

alter table public.planned_meal_items
  add column sugars double precision,
  add column saturated_fat double precision,
  add column salt double precision;
