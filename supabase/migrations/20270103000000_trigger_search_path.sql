-- Relecture sécurité (décisions du 20 décembre 2026) : chemin de recherche
-- figé pour la fonction du trigger de synchronisation, comme le demande
-- l'outil d'alerte de Supabase (function_search_path_mutable). Elle ne lit
-- aucune table : le comportement ne change pas.

alter function public.set_server_updated_at() set search_path = '';
