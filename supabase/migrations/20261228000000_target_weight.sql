-- Recalcul des cibles (F2, décisions du 20 décembre 2026). Miroir de Drift
-- (schéma v10).
--
-- Poids (kg) ayant servi au calcul d'une cible : la tendance des pesées.
-- Sert à proposer un recalcul quand la tendance s'en écarte. Null pour les
-- cibles calculées avant cette version.

alter table public.daily_target_snapshots
  add column weight_kg double precision
    check (weight_kg is null or weight_kg > 0);
