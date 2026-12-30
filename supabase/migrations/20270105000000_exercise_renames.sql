-- Exercices renommés ou fusionnés (30 décembre 2026). Miroir de Drift
-- (schéma v16) : l'ancien nom mène au nouveau lors des imports.

alter table public.exercise_settings
  add column renamed_to text
    check (length(trim(renamed_to)) > 0 and length(renamed_to) <= 100);
