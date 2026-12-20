-- Accord sur la politique de confidentialité (décisions du 20 décembre
-- 2026). Même mécanisme que l'avertissement médical : daté, versionné.
-- Sans accord sur la version actuelle, l'app n'envoie rien à Supabase
-- (vérifié par la synchronisation, avant tout envoi).

alter table public.user_consents
  drop constraint user_consents_kind_check;

alter table public.user_consents
  add constraint user_consents_kind_check
    check (kind in ('medicalDisclaimer', 'privacyPolicy'));
