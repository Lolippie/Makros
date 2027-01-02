-- Profil et objectifs (décisions du 2 janvier 2027). Miroir de Drift
-- (schéma v17).
--
-- Maintien indiqué par l'utilisateur (kcal par jour, sport compris) : il
-- remplace l'estimation. Cible variable selon le sport, ou égale chaque jour.

alter table public.user_profiles
  add column maintenance_kcal double precision
    check (maintenance_kcal is null or maintenance_kcal between 1000 and 6000),
  add column varies_with_sport boolean not null default true;

-- Protéines et lipides choisis (g par kilo) ; null : valeurs conseillées.

alter table public.user_goals
  add column protein_grams_per_kg double precision
    check (protein_grams_per_kg is null or protein_grams_per_kg between 1.2 and 3),
  add column fat_grams_per_kg double precision
    check (fat_grams_per_kg is null or fat_grams_per_kg between 0.6 and 2);
