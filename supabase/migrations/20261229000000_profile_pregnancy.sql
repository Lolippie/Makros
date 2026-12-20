-- Garde-fous nutritionnels (relecture « coach », décisions du 20 décembre
-- 2026). Miroir de Drift (schéma v11).
--
-- Grossesse ou allaitement : aucun déficit calorique n'est appliqué et
-- l'app conseille un suivi par un professionnel de santé. Donnée de santé :
-- protégée comme le reste du profil (RLS, export et suppression RGPD).

alter table public.user_profiles
  add column pregnant_or_breastfeeding boolean not null default false;

-- Diet break (sèche seulement) : premier jour des 10 jours au maintien
-- proposés après 3 semaines de stagnation. Seul le dernier est gardé.
alter table public.user_goals
  add column diet_break_start_date date;
