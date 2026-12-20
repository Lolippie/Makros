# Front : à faire

Écrans et flux à brancher sur le back déjà prêt (services de `packages/application`). Rien n'est commencé : le back passe d'abord (décision du 3 décembre 2026). Détails et décisions dans `AUDIT.md` (section indiquée).

## Cibles et planning

- [ ] **Planning sportif (F7)** : saisie des séances par jour, copie d'une semaine (`PlanningService.copyWeek`). En cas de `WeekNotEmptyException`, demander « Remplacer les jours à venir ? » puis relancer avec `replace: true`. (§ 22)
- [ ] **Recalcul des cibles** : après la copie, afficher le résultat de `WeekCopy.targets`. Sans profil, objectif ou pesée (`skipped`), dire ce qui manque. (§ 23)
- [ ] **Recalcul proposé** : après un changement de profil (`ProfileUpdate.shouldSuggestRecalculation`) ou quand `TargetService.shouldSuggestRecalculation` est vrai, proposer « Recalculer mes cibles ? » ; si oui, `TargetService.recalculate`. (§ 20, 23)
- [ ] **Transition périmée** : si `TargetRecalculation.transitionOutdated`, prévenir que la transition en cours ne correspond plus à la nouvelle cible et proposer d'en créer une nouvelle. La création des transitions (écran et service) reste à faire. (§ 23)
- [ ] **Jours invalides (A2)** : afficher et expliquer les jours dont la cible est insuffisante.

## Suivi

- [ ] **Tableau de bord (BODY-07)** : périodes 7, 30, 90 jours (`DashboardService.build`). (§ 21)
- [ ] **Projection du poids (NUT-07)** : date estimée et fourchette (`ProgressService.weightProjection`), avertissement si le rythme de perte est trop rapide. (§ 22)
- [ ] **Corps** : masse musculaire (% ou kg), mensurations, profil. (§ 20)

## Repas

- [ ] **Semaine de repas par l'IA** : écrans de génération, coffre sécurisé pour la clé, information RGPD avant le premier appel (voir `docs/taches-importantes`). (§ 16)
- [ ] **Courses** : génération de la liste, cases cochées, rangement dans le garde-manger. (§ 17)
- [ ] **Favoris et saisie rapide** : suggestions, recherche, réutilisation d'un repas. (§ 18)
- [ ] **Repas prévus, garde-manger, recettes faisables.** (§ 13 à 15)

## Compte

- [ ] **RGPD (F12)** : export (enregistrer ou partager le fichier, synchroniser avant) et suppression du compte avec double confirmation. (§ 12)
