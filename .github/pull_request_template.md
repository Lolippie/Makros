## Résumé

<!-- En 2-3 phrases : ce que fait cette PR et pourquoi. -->

## Type de changement

- [ ] Nouvelle fonctionnalité
- [ ] Correction de bug
- [ ] Refactor (sans changement de comportement)
- [ ] Données / migration (schéma Drift ou Supabase)
- [ ] CI/CD, sécurité, documentation

## Lien avec le cahier des fonctionnalités

<!-- IDs concernés (ex. LOG-04, FOOD-02) et lot du plan (AUDIT.md). -->

## Changements de comportement visibles

<!-- Ce qui change pour l'utilisateur (calculs, règles métier, données).
     Écrire « Aucun » si c'est un refactor pur. -->

## Décisions prises

<!-- Décisions produit ou techniques actées, avec leur date. -->

## Tests

<!-- Tests ajoutés ou modifiés ; ce qui a été vérifié à la main (ex. API réelle). -->

## Checklist

- [ ] `dart format`, `dart analyze --fatal-infos` et les tests passent en local
- [ ] Aucun secret ni donnée personnelle dans le diff (clés, mots de passe, e-mails, fichiers de config locaux)
- [ ] Schéma modifié : migration ajoutée (Drift `schemaVersion` et/ou `supabase/migrations/`) et code Drift régénéré
- [ ] Données manquantes jamais remplacées par 0 ; aucune valeur inventée
- [ ] `AUDIT.md` mis à jour et, si besoin, `docs/taches-importantes/`
