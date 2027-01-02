# Makros — Audit du projet

**Date :** 2 décembre 2026
**Phase :** 1 — lecture et compréhension (aucune modification de code dans cette phase)
**Références :** `Makros_Cahier_fonctionnalites.md` et `Makros_Rapport_technique.md` (versions du 28 novembre 2026), décisions prises le 2 décembre 2026, dépôt Git branche `main` (commit `14dd228` + travail non commité).

> **Lecture :** journal daté. Les sections 1 à 7 décrivent le projet au 2 décembre 2026 ; les suivantes, chaque lot livré ensuite. État actuel (30 décembre 2026) : `docs/Makros_Rapport_technique.md`. Reste à faire : `docs/front/a-faire.md` et `docs/taches-importantes/README.md`.

---

## 1. Ce que fait le projet aujourd'hui

Makros est un monorepo Dart/Flutter (workspace pub + Melos) avec 5 packages :

| Package | Dossier | Contenu réel |
|---|---|---|
| `makros_models` | `packages/models` | ~30 fichiers de modèles immuables (utilisateur, objectifs, aliments, repas, activité, courses). Seul `UserGoal` contient de la logique (validation, historique, `copyWith`). |
| `makros_nutrition` | `packages/domain` | Moteur métier pur (~3 200 lignes) : calcul énergétique, macros, transition, planning hebdomadaire, bilans journalier/hebdo, tendances poids et masse grasse, suivi des objectifs. **387 tests**, tous au vert. |
| `makros_data` | `packages/data` | Vide (pubspec seul). |
| `makros_core` | `packages/core` | Vide (pubspec seul). |
| `makros_app` | `apps/makros_app` | Gabarit Flutter par défaut (compteur). **Ne dépend d'aucun package du projet.** |

**En pratique :** aucune donnée n'est saisie, stockée ou affichée. Le projet est une bibliothèque de calcul testée, sans persistance ni interface.

**État des outils (vérifié le 2 décembre 2026) :**

| Contrôle | Résultat |
|---|---|
| `dart analyze` (models, domain) | Aucun problème |
| `dart test` (domain) | 387 tests réussis |
| `flutter analyze` (app) | Aucun problème |
| `flutter test` (app) | 1 test réussi (compteur par défaut) |
| `dart format --set-exit-if-changed` | **Échec** : 14 fichiers non formatés |
| CI | Absente |

**Travail non commité présent dans le dépôt** (repris tel quel par cet audit) :
- refonte de `NutritionPlanningService` (orchestrateur calcul → transition → distribution) ;
- nouveau `NutritionActivityRedistributionService` (ancienne logique A2 extraite du planning) avec config, exception, résultat et tests ;
- tests `nutrition_planning_a2_test.dart` et `nutrition_services_test.dart` supprimés, remplacés par `macro_calculator_service_test.dart`, `secondary_nutrition_service_test.dart` et `nutrition_activity_redistribution_service_test.dart` ;
- corrections faites plus tôt dans la session : bornes masse grasse 3–60 % (+4 tests), suppression du doublon `nutritional_transition.dart`, `.gitignore` racine, `.dart_tool/` retiré de l'index, rapport mis à jour dans `docs/`.

---

## 2. Fonctionnalités attendues → état

Légende : **Fait** (domaine implémenté et testé) · **Partiel** (modèle seul ou logique incomplète) · **Absent** · **Divergent** (implémenté différemment de la doc ou d'une décision).
Remarque : « Fait » signifie que la logique métier existe. Aucune fonctionnalité n'est encore utilisable par un utilisateur (ni persistance ni UI).

### Profil et compte

| ID | Fonctionnalité | État | Fichiers |
|---|---|---|---|
| USR-01 | Créer son profil | Partiel (modèle) | `models/lib/user/user_profile.dart`, `user.dart` |
| USR-02 | Modifier le profil + recalcul proposé | Fait côté back (section 20) : recalcul proposé si taille, naissance, sexe ou activité changent | `body_trend.dart`, `ProfileService` |
| USR-03 | Compte et synchronisation | Absent | — |
| USR-04 | Préférences | Absent | — |
| USR-05 | Confidentialité (export, suppression) | Absent | — |

### Objectifs et phases

| ID | Fonctionnalité | État | Fichiers |
|---|---|---|---|
| GOAL-01 | Choisir une phase cut/bulk/maintenance | Fait | `models/lib/user/user_goal.dart` |
| GOAL-02 | Cibles poids / masse grasse indépendantes | Fait | `user_goal.dart`, `user_goal_validation.dart` |
| GOAL-03 | Méthode de mesure associée | Fait | `common/measurement_method_normalizer.dart` |
| GOAL-04 | Ajustement calorique configurable | Fait | `domain/lib/nutrition/nutrition_calculator_service.dart`, `config/nutrition_calculation_config.dart` |
| GOAL-05 | Transition progressive | Fait ; proposition et démarrage (§ 24) | `TargetService.proposeTransition`, `nutrition_transition_service.dart`, `models/.../nutrition_transition.dart` |
| GOAL-06 | Historique et marqueurs d'atteinte | Fait | `user_goal.dart` (`markAchieved`, `close`, `repairHistory`) |
| GOAL-07 | Visualisation de l'atteinte | Absent | — |

### Calcul et planification

| ID | Fonctionnalité | État | Fichiers |
|---|---|---|---|
| NUT-01 | Estimer les besoins | Fait | `nutrition_calculator_service.dart` |
| NUT-02 | Calculer les macros | **Divergent** : deux jeux de coefficients (bulk lipides 0,9 g/kg dans l'un, 1,0 g/kg dans l'autre) | `config/macro_calculation_config.dart`, `config/nutrition_target_distribution_config.dart` |
| NUT-03 | Journal d'activité prévu | Partiel (modèle, une séance par jour) | `models/lib/sport/planned_active_day.dart` |
| NUT-04 | Répartition jours actifs / repos | **Divergent** : deux mécanismes concurrents ; la règle A2 n'est pas appliquée dans le planning (voir § 4, C1) | `nutrition_planning_service.dart`, `nutrition_target_distribution_service.dart`, `nutrition_activity_redistribution_service.dart` |
| NUT-05 | Copier une semaine | Back fait (planning sportif) | `copyWeekPlan`, `PlanningService.copyWeek` |
| NUT-06 | Recalcul proposé selon le poids de référence | Fait (+ doublon `shouldRecalculateForWeightChange`) ; poids de référence = poids enregistré avec les cibles | `weight_progress_service.dart`, `TargetService.shouldSuggestRecalculation` |
| NUT-07 | Estimation d'évolution | Back fait (tendance mesurée) | `projectWeight`, `ProgressService` |
| NUT-08 | Plusieurs séances par jour | Absent | — |

### Journal et bilans

| ID | Fonctionnalité | État | Fichiers |
|---|---|---|---|
| LOG-01 | Journal par date et type de repas | Partiel (modèle) | `models/lib/alimentation/daily_meal.dart`, `meal_type.dart` |
| LOG-02 | Ajouter des aliments avec quantité et unité | Partiel : la quantité est supposée en grammes (`/100`), il n'y a pas d'unité | `meal_item.dart` |
| LOG-03 | Modifier / supprimer | Absent (pas de persistance) ; recalcul assuré par les services | — |
| LOG-04 | Comparer aux cibles | Fait | `daily_nutrition_service.dart`, `daily_nutrition_goal_evaluator.dart` |
| LOG-05 | Bilan hebdomadaire | Fait | `weekly_nutrition_service.dart` |
| LOG-06 | Validation manuelle | Fait (côté domaine ; la révocation en base reste à faire) | `daily_nutrition_validation.dart`, `daily_nutrition_service.dart` |
| LOG-07 | Réutilisation des repas | Fait côté back (section 18) : récents, copie d'un repas | `quick_add.dart`, `QuickAddService` |
| LOG-08 | Historique / calendrier | Absent (UI) | — |

### Catalogue, repas, recettes

| ID | Fonctionnalité | État | Fichiers |
|---|---|---|---|
| FOOD-01 | Rechercher un aliment | Absent | — |
| FOOD-02 | Scan Open Food Facts | Absent | — |
| FOOD-03 | Aliment personnalisé | Partiel (modèle) | `food.dart`, `macros.dart` |
| FOOD-04 | Favoris | Fait côté back (section 18) | `favorite.dart`, `FavoriteRepository` |
| FOOD-05 | Catégories | Partiel (enums) | `food_category.dart`, `nutritional_category.dart` |
| FOOD-06 | Lieux d'achat | Partiel : `BuyingPlaceBrand` existe mais n'est pas exporté ; `Food.buyingPlaceBrandId` est une `String` | `other/buying_place_brand.dart` |
| FOOD-07 | Provenance et qualité des données | Absent | — |
| MEAL-01 | Repas type | Partiel (modèle `Meal`) | `meal.dart` |
| MEAL-02 | Recette | **Divergent** : `Meal` = repas + étapes (fusion) alors que la décision est `Recipe` distinct ; pas de classe `Recipe` | `meal.dart`, `recepie/recepie_step.dart` |
| MEAL-03…06 | Réutiliser, favoris, glisser-déposer, planifier | Absent | — |

### Suivi corporel

| ID | Fonctionnalité | État | Fichiers |
|---|---|---|---|
| BODY-01 | Historique du poids | Fait (domaine) | `weight_progress_service.dart` |
| BODY-02 | Historique masse grasse | Fait (domaine) | `body_fat_progress_service.dart` |
| BODY-03 | Masse musculaire | Fait côté back (section 20) : % ou kg, suivi seulement | `muscle_mass_history.dart`, `MeasurementRepository` |
| BODY-04 | Tendances | Fait | services de progression |
| BODY-05 | Suivi des cibles | **Divergent** : tolérance poids 0,1 kg (doc 1 kg) qui pose le marqueur ; cible gras en bulk symétrique (doc : plafond) | `goal_progress_service.dart`, `weight_progress_config.dart`, `body_fat_goal_progress_service.dart` |
| BODY-06 | Recalcul nutritionnel | Fait | `user_goal_progress_service.dart` |
| BODY-07 / 08 | Tableau de bord, mensurations | Faits côté back (sections 20 et 21) | `dashboard.dart`, `DashboardService` |

### Courses

| ID | Fonctionnalité | État | Fichiers |
|---|---|---|---|
| SHOP-01 / 02 | Liste, statuts | Fait côté back (section 17) | `shopping/*.dart`, `ShoppingRepository` |
| SHOP-03 / 05 | Enseignes, SIREN | Remplacé par un magasin en libellé libre (enum et SIREN retirés le 20 décembre 2026) | `ShoppingItem.store` |
| SHOP-04 / 06 | Génération depuis repas, alternatives | Back fait (sections 17 et 25) | `shopping_needs.dart`, `food_alternatives.dart`, `ShoppingService`, `ShoppingAlternativesService` |

### Transverse

| Élément | État |
|---|---|
| Couche data (Drift, hors ligne d'abord) | Absent |
| Synchronisation Supabase, auth | Absent |
| Interface Flutter | Absent |
| Intégration Open Food Facts | Absent |
| CI (format, analyse, tests) | Absent |

---

## 3. Code dont le rôle n'est pas clair pour moi

Je ne modifierai ni ne supprimerai ces éléments sans ton accord.

| # | Élément | Constat | Hypothèse |
|---|---|---|---|
| U1 | `packages/domain/domain.dart` | Fichier vide (un saut de ligne), hors de `lib/` | Reste d'une génération ; à supprimer |
| U2 | `nutrition/config/nutrition_planning_config.dart` et `nutrition/exceptions/nutrition_planning_exception.dart` | Plus utilisés depuis la refonte du planning (référencés seulement par eux-mêmes) | Restes de l'ancien planning A2 |
| U3 | `nutrition/exceptions/body_fat_progress_exception.dart` | Doublon de `progress/exceptions/body_fat_progress_exception.dart` (mêmes noms de classes) ; seul celui de `progress/` est importé | Ancienne copie |
| U4 | `models/lib/user/enum/goal_direction.dart` (`GoalDirection`) | Non exporté, jamais utilisé ; redondant avec `GoalType` | Ancien modèle |
| U5 | `NutritionGoalType` (dans `nutrition_target_distribution_config.dart`) | Copie de `GoalType` avec conversion manuelle dans le planning | Découplage voulu ou doublon ? |
| U6 | `NutritionActivityRedistributionService` | Logique A2 (score d'activité, plafonds, jour insuffisant visible) qui n'est appelée par aucun service, seulement par ses tests | Brique prévue pour remplacer ou compléter la distribution ? |
| U7 | `WeeklyNutritionConfig` | Jamais utilisé par `WeeklyNutritionService` | Option prévue non branchée |
| U8 | `UserStatistics` | Non exporté, jamais utilisé | Cache dénormalisé pour l'accueil ? |
| U9 | `PlannedActiveDay.weekPlanId` | Le cahier dit qu'il n'y a pas besoin de `WeekPlan` | Reste d'un ancien modèle |
| U10 | `PlannedActiveDay.targetMacros` | Lu par `DailyNutritionService`, mais rien ne le remplit : le planning produit des `DailyNutritionTarget` (sans fibres) | Raccord planning → bilan à écrire dans la couche app/data |
| U11 | `DailyMeal.recipeId` | Pointe vers quoi : `Meal` ou une future `Recipe` ? | — |
| U12 | `NutritionVariance.caloriesReached`, `proteinReached`… | Sémantique « ≥ cible » qui contredit l'évaluateur (fourchettes) ; jamais utilisés | Restes d'une ancienne version |
| U13 | `MacroCalculationIssue.lowFat`, `lowProtein` | Jamais émis | Prévu pour plus tard ? |
| U14 | `NutritionCalculatorService.shouldRecalculateForWeightChange` | Doublon de `WeightProgressResult.shouldSuggestRecalculation` | Ancienne API |
| U15 | `SecondaryNutritionService` / `SecondaryNutrients` | Non utilisé par les bilans ; les fibres existent à la fois dans `Macros.fiber` et `SecondaryNutrients.fiber` | Fonctionnalité future (sel, sucres…) |
| U16 | `NutritionTransition.status` (`pending`, `inProgress`) | Le service recalcule le statut effectif à partir des dates ; la valeur stockée n'est utilisée que pour vérifier la cohérence avec `completedAt` et `cancelledAt` | Champ à garder pour la persistance ? |
| U17 | `UserProfile.age` | Utilise `DateTime.now()`, jamais appelé (le calculateur a sa propre fonction d'âge) | À supprimer ou à paramétrer |

---

## 4. Constats préliminaires (classés ; seront vérifiés et corrigés en phase 2)

### Critique

| # | Problème | Détail | Fichiers |
|---|---|---|---|
| C1 | **Le planning n'applique pas la règle A2** | `NutritionTargetDistributionService` renvoie `days: []` pour **toute la semaine** dès qu'un jour est insuffisant. A2 exige au contraire que ce jour reste visible en `invalid`, sans dégrader les autres. La logique A2 existe dans `NutritionActivityRedistributionService`, qui n'est pas branché. | `nutrition_target_distribution_service.dart`, `nutrition_planning_service.dart` |
| C2 | **Deux mécanismes de répartition concurrents** | Distribution (dépense réelle de chaque séance + modulation des glucides) contre redistribution (score d'activité × kcal par point). Le service de redistribution indique lui-même qu'il ne doit pas être appliqué après un autre mécanisme. | idem + `nutrition_activity_redistribution_service.dart` |

### Important

| # | Problème | Détail |
|---|---|---|
| I1 | Tolérance de poids | `WeightProgressConfig.goalToleranceKg` vaut **0,1 kg** (la doc dit 1 kg), et l'état `reached` dans la tolérance **pose le marqueur historique**. Contraire à la décision « 1 kg = affichage seulement ». |
| I2 | Masse grasse en bulk | Comparaison symétrique (`abs ≤ tolérance`), alors que le cahier dit « en bulk la cible de gras est un **plafond** ». |
| I3 | Provenance de la méthode masse grasse | `preferLatestMeasurementMethod` (réservé à l'affichage) met `hasSelectedMethod = true`. Une analyse exploratoire peut donc verrouiller un objectif si la méthode la plus récente correspond à la cible. Risque signalé dans le rapport et toujours présent. |
| I4 | Fibres inconnues comptées à 0 | `Macros.fiber` vaut 0 par défaut. Un aliment sans donnée de fibres (fréquent sur Open Food Facts) fait échouer l'objectif fibres. Contraire au principe « valeur manquante ≠ 0 ». |
| I5 | Coefficients de macros dupliqués et divergents | `MacroCalculationConfig` (bulk : 1,8 / 0,9) et `NutritionTargetDistributionConfig` (bulk : 1,8 / **1,0**). Le minimum calorique de A2 et les macros du planning ne sont pas calculés avec les mêmes valeurs. |
| I6 | Coefficients sportifs perdus dans la redistribution | L'ancien planning avait 7 coefficients configurables (natation 1,2, cardio 1,2, marche 0,5…). La nouvelle redistribution code en dur course = 1,3 et 1,0 pour tout le reste, et ses valeurs par défaut ont changé (200 au lieu de 250 kcal, 100 au lieu de 150 kcal par point). |
| I7 | Tests supprimés | Avant : 45 tests (planning 36 + A2 9). Après : 38 (planning 16 + redistribution 22). Il faut vérifier quels cas A2 ne sont plus couverts. |
| I8 | Horloge implicite | `NutritionCalculatorService.calculateRestingEnergyExpenditure` utilise `DateTime.now()` si `referenceDate` est absent, et `UserProfile.age` utilise aussi `DateTime.now()`. Contraire au principe « pas d'heure système implicite ». |

### Mineur

| # | Problème |
|---|---|
| M1 | 14 fichiers non formatés (`dart format`). |
| M2 | Code mort : voir U1–U4, U7, U12–U14, U17. |
| M3 | 3 helpers de jour civil (`civil_calendar.dart`, `nutrition_calendar.dart`, `UserGoal._civilDay`) + 6 conversions recopiées dans les services. |
| M4 | `NutritionTransitionService.calculateNextStepDate` renvoie une date locale, alors que le reste du domaine utilise des jours civils en UTC. |
| M5 | Commentaire de `DailyNutritionValidation` (« déclaration explicite de **réussite** ») contraire au contrat (« journée traitée, pas réussie »). |
| M6 | `MealItem` : quantité implicitement en grammes, pas d'unité (ml, pièce, portion Open Food Facts). |
| M7 | Nommage : dossier `recepie/`, fichier `shopping_item_statut.dart`, mélange français/anglais dans les messages. |
| M8 | SDK : l'app exige `^3.13.7`, les packages `^3.9.0`. |
| M9 | `BuyingPlaceBrand` : Intermarché et Netto partagent le même SIREN, de même que Casino, Spar et Vival. |
| M10 | Pas de fichier barrel `lib/makros_nutrition.dart` : imports par chemins profonds. |
| M11 | Pas de CI. |

### Sécurité

Aucun secret en dur, aucune entrée réseau ni fichier, aucune requête : le domaine est pur. Les risques apparaîtront avec la couche data : RLS Supabase par utilisateur, clés dans la configuration et pas dans le code, User-Agent identifiable et licence ODbL pour Open Food Facts, données corporelles absentes des logs.

---

## 5. Questions

### Lot 1 (posé le 2 décembre 2026)

1. Quel mécanisme de répartition hebdomadaire fait foi (C1, C2, U6) ?
2. Tolérance et marqueur du poids (I1) : quelles valeurs ?
3. Masse grasse en bulk (I2) : plafond ou zone symétrique ?
4. Code mort : quels éléments puis-je supprimer (U1–U4, U7, U12, U14, U17) ?

### Lot 2 (à poser ensuite)

- Fibres inconnues (I4) : rendre `Macros.fiber` nullable ?
- `Meal` / `DailyMeal` / `Recipe` : renommer pour coller à ta définition (« Meal = repas consommé ») ?
- `weekPlanId`, `UserStatistics`, `SecondaryNutritionService` : garder ou retirer ?
- Semaine du lundi au dimanche obligatoire, ou 7 jours consécutifs quelconques ?

---

## 6. Suivi des corrections

Branche `audit/phase-2`. Après chaque lot : `dart analyze` sans erreur, `dart test` au vert.

### Décisions du lot 1 (2 décembre 2026)

| # | Question | Réponse |
|---|---|---|
| 1 | Mécanisme de répartition | Distribution + règle A2 ; la redistribution par score sera supprimée avec accord |
| 2 | Poids | 1 kg pour l'affichage (« proche ») ; marqueur seulement si la cible est atteinte ou franchie |
| 3 | Masse grasse en bulk | Plafond, comme le cahier |
| 4 | Code mort | Suppression autorisée : fichiers orphelins, API redondantes, `WeeklyNutritionConfig` |

### Commits

| Commit | Nature | Constat | Tests |
|---|---|---|---|
| `7affabd` | Reprise | Travail en cours (refactor planning / redistribution) commité tel quel | 387 |
| `2a08fab` | Chore | `.dart_tool/` et `build/` ignorés | — |
| `3fce5a1` | Correction | Doublon `nutritional_transition.dart` supprimé | — |
| `04d8ce9` | Correction | Bornes masse grasse 3–60 % + tests aux limites | — |
| `8d807c2` | Doc | Rapport technique aligné sur le dépôt | — |
| `2b4dde0` | Style | **M1** : `dart format` | 387 |
| `6e3c128` | Nettoyage | **U1–U4, U7, U12, U14, U17** supprimés | 386 |
| `f61dc54` | Correction | **C1/C2** : règle A2 dans la Distribution (7 jours toujours, jour insuffisant visible en invalid, coefficient global, `targetMacros` prêt pour le bilan) | 392 |
| `8f1ad18` | Correction | **I1** : tolérance poids 1 kg pour l'affichage, état `near`, marqueur strict | 398 |
| `ca654c7` | Correction | **I2** : masse grasse en bulk = plafond | 399 |
| `be33034` | Correction | **I8** : `referenceDate` obligatoire dans le calculateur (plus de `DateTime.now()`) | 399 |
| `9f83932` | Correction | **I5** : coefficients de macros dans une config unique, lipides bulk 1,0 g/kg | 400 |
| `57c2af6` | Correction | **I3** : provenance de la méthode de gras (`BodyFatMethodSelection`), analyse exploratoire refusée pour les objectifs | 403 |
| `5ab832a` | Correction | **I4** : `Macros.fiber` nullable, fibres inconnues jamais comptées à 0 | 408 |

### Décisions du lot 2 (2 décembre 2026)

| # | Question | Réponse |
|---|---|---|
| 5 | Supprimer la redistribution par score ? | Précision donnée : le but est de calculer les calories de la semaine selon l'objectif et la dépense prévue. **Confirmation de suppression en attente** (voir ci-dessous). |
| 6 | Fibres inconnues | `null`, jamais 0 |
| 7 | Méthode de gras exploratoire | Ajouter le mode de sélection, refuser l'exploratoire pour les objectifs |
| 8 | Coefficients de macros | Config unique, lipides bulk 1,0 g/kg |

**À propos de la question 5.** Le calcul des calories de la semaine selon l'objectif et la dépense prévue est assuré par `NutritionPlanningService` :
- le calculateur part du métabolisme de repos × activité hors sport, ajoute les séances prévues (MET × durée × poids), puis applique l'ajustement cut/bulk pour obtenir le budget ;
- la Distribution donne à chaque jour la dépense réelle de sa séance, avec la règle A2.

`NutritionActivityRedistributionService` ne calcule rien à partir de l'objectif ni de la dépense. Il déplace des calories déjà fixées selon un score heuristique (minutes × coefficient de sport × 100 kcal par point). Il fait donc doublon avec la Distribution, en moins précis.

### Lot 3 : suppression confirmée et mineurs (2 décembre 2026)

Décisions : suppression de la redistribution par score confirmée ; corriger les mineurs sans impact visible, puis passer à la phase 3.

| Commit | Nature | Constat | Tests |
|---|---|---|---|
| `a5e478e` | Nettoyage | **C2, U6, I6, I7** : `NutritionActivityRedistributionService` supprimé (+ config, exception, résultat, 22 tests) | 386 |
| `0432322` | Refactor | **M3** : un seul helper `civilDay` dans `makros_core` (+2 tests core) | 386 + 2 |
| `97bf36d` | Correction | **M4** : prochain palier de transition en jour civil UTC | 386 + 2 |
| `6b27117` | Doc | **M5** : commentaire de `DailyNutritionValidation` conforme au contrat | — |
| `780c5ee` | Renommage | **M7** : `recepie/` → `recipe/`, `shopping_item_statut` → `shopping_item_status` | 386 + 2 |
| `719e52b` | Ajout | **M10** : point d'entrée `makros_nutrition.dart` + test d'API publique | 387 + 2 |
| `28caf74` | CI | **M11** : GitHub Actions (format, analyse `--fatal-infos`, tests packages + app) | 387 + 2 |

### État des constats

| # | État |
|---|---|
| C1, C2 | **Corrigé** |
| I1–I8 | **Corrigé** (I6, I7 sans objet après suppression de la redistribution) |
| M1, M3, M4, M5, M7, M10, M11 | **Corrigé** |
| U1–U4, U6, U7, U12, U14, U17 | **Supprimé** |
| M6 (unité des `MealItem`) | Ouvert : relève de la phase 3 (F1) |
| M8 (SDK `^3.13.7` dans l'app, `^3.9.0` dans les packages) | Conservé : sans effet, le workspace résout sur le SDK installé (Dart 3.13.7) |
| M9 (SIREN partagés) | **Clos** (20 décembre 2026) : enum des enseignes supprimé, magasin en libellé libre (section 17) |
| U5 (`NutritionGoalType` doublon de `GoalType`) | **Clos** (20 décembre 2026) : gardé, découplage voulu, conversion testée |
| U8, U11, U13 | **Supprimé** (commit `8311d9f` pour U8 et U13 ; `DailyMeal` a disparu avec le renommage Meal/Recipe) |
| U9 (`PlannedActiveDay.weekPlanId`) | **Clos** (20 décembre 2026) : gardé, `WeekPlan` est persisté (repas prévus) |
| U15 (nutriments secondaires) | **Clos** (20 décembre 2026) : branché au tableau de bord (section 31) |
| U16 (`NutritionTransition.status`) | **Clos** (20 décembre 2026) : gardé et documenté comme indicatif |
| U10 (`PlannedActiveDay.targetMacros` jamais rempli) | Clos : les cibles passent par `DailyTargetSnapshot` (`TargetService`, section 23) |
| U18 (fichier vide) | **Supprimé** (commit `8311d9f`) |

### État des outils à la fin de la phase 2

| Contrôle | Résultat |
|---|---|
| `dart format --set-exit-if-changed` | OK |
| `dart analyze --fatal-infos` (core, models, domain, data) | Aucun problème |
| `dart test` | core : 2 ; domain : 387 ; tous réussis |
| `flutter analyze` / `flutter test` (app) | OK / 1 test |
| CI GitHub Actions | Créée, **pas encore exécutée** (branche non poussée) |

---

## 7. Phase 3 : plan proposé (à valider)

Hypothèses : décisions déjà prises (hors ligne d'abord avec Drift + Supabase ; Meal = repas consommé, Recipe distinct ; échéance lointaine). Complexité : S (≤ 1 jour), M (2–4 jours), L (≥ 1 semaine).

| Ordre | Lot | Contenu | Dépend de | Cx | IDs couverts |
|---|---|---|---|---|---|
| F1 | **Modèles prêts pour la persistance** | Renommages Meal/Recipe ; classe `Recipe` (ingrédients, étapes, portions) ; `MealItem` avec unité et copie figée des valeurs nutritionnelles ; champs de synchro (`updatedAt`, `deletedAt`, `version`) ; cardinalité des séances ; nettoyage U8/U9/U11/U13/U18 | — | M | MEAL-02, LOG-02, NUT-08, M6 |
| F2 | **Flux métier de bout en bout** | Raccord planning → `PlannedActiveDay.targetMacros` + `macroStatus` → bilan ; test d'intégration profil → objectif → semaine → repas → bilan → recalcul proposé | F1 | S | U10, roadmap n°2 |
| F3 | **Couche data locale (Drift)** | Schéma, migrations, repositories, tests sur SQLite en mémoire ; révocation de la validation manuelle à l'ajout d'un repas ; écriture des marqueurs avec contrôle de version | F1 | L | USR-01/02, GOAL-06, LOG-03/06, BODY-01/02 |
| F4 | **Socle de l'app** | Navigation (Accueil, Journal, Planning, Objectifs, Progression, Paramètres), gestion d'état, injection des repositories et services | F3 | M | — |
| F5 | **Profil et objectifs** | Saisie et modification du profil, phase, cibles, méthode de mesure, transition, historique | F4 | M | USR-01/02, GOAL-01…06 |
| F6 | **Journal alimentaire** | Repas par date, aliments personnalisés, recherche locale, quantités, modification et suppression, validation manuelle | F4 | L | LOG-01…04, LOG-06, LOG-08, FOOD-03 |
| F7 | **Planning hebdomadaire** | Saisie des activités, cibles par jour, affichage et explication des jours invalides (A2) | F4, F2 | M | NUT-03, NUT-04 |
| F8 | **Bilans** | Jour et semaine : couverture, réussite, jours sans cible, fibres inconnues | F6, F7 | M | LOG-04, LOG-05 |
| F9 | **Mesures et progression** | Pesées, masse grasse avec méthode, tendances, états proche / atteint, suggestion de recalcul | F5 | M | BODY-01, 02, 04, 05, 06 |
| F10 | **Open Food Facts** | Recherche, scan du code-barres, cache local, attribution ODbL, User-Agent, repli sur la saisie manuelle | F6 | L | FOOD-01, 02, 07 |
| F11 | **Synchronisation Supabase** | Authentification, RLS par utilisateur, file d'opérations, règles de conflit (dernière écriture pour les repas, marqueurs monotones) | F3 | L | USR-03 |
| F12 | **Avant partage** | Export et suppression des données, confidentialité | F11 | M | USR-05 |
| V2 | Favoris, recettes (UI), copie de semaine, courses, tableau de bord, masse musculaire | — | — | — | LOG-07, MEAL-*, NUT-05, SHOP-*, BODY-03/07 |

**Points des documents que je signale plutôt que d'implémenter tels quels :**
- **SIREN pour les enseignes (SHOP-05)** : un SIREN désigne une société, pas une enseigne. Intermarché et Netto partagent déjà le même dans le code. Alternative : une table d'enseignes éditable avec libellé libre, en s'appuyant sur le champ `stores` d'Open Food Facts.
- **Scan sur le Web (FOOD-02)** : l'accès caméra dans le navigateur est moins fiable. Alternative : scan sur Android, saisie manuelle du code-barres sur le Web.
- **Courses générées depuis les repas (SHOP-04)** : la conversion d'unités (g, ml, pièce) est ambiguë. Il faut la reporter après la décision sur les unités en F1.

---

## 8. Phase 3 : avancement

### Décisions du plan (2 décembre 2026)

| Sujet | Décision |
|---|---|
| Ordre | F1 → F2 → F3 (Drift) → **F11 (Supabase) juste après Drift** → F4–F10 → F12 |
| Repas et recettes | `DailyMeal` → `Meal` (repas consommé), ancien `Meal` → `Recipe` |
| Séances | Plusieurs séances par jour |
| Gestion d'état | `riverpod: ^3.5.0` |
| Android | APK signé sur GitHub Releases |
| Web | **Consultation seule** (bilans, planning, progression) ; dépend de F11 pour afficher des données |
| Hébergement Web | Cloudflare Pages (recommandé pour la grande échelle : CDN mondial, bande passante illimitée gratuite) |
| Déploiement | Sur tag `vX.Y.Z` |

### Fait

| Commit | Lot | Contenu |
|---|---|---|
| `3ef6197` | F1a | Renommages Meal / Recipe, `Recipe.macrosPerServing`, premiers tests models |
| `bc1f50c` | F1b | Unités g / ml / portion, copie figée des valeurs dans `MealItem` (M6) |
| `3ef7bd2` | F1c | Plusieurs séances par jour (`PlannedSession`) |
| `85fddce` | CI/CD | `release.yml` (APK + Web sur tag), signature Android, identifiant `io.github.lolippie.makros`, `docs/DEPLOIEMENT.md` |

Tests : core 2, models 6, domain 390, app 1. Le build Web passe en local. **Le build APK n'a pas pu être vérifié en local** : le JDK d'Android Studio est incomplet (`jbr/lib/tzdb.dat` manquant). La CI utilise son propre JDK.

| `f67ea9e` | CI | Format oublié sur un fichier, détecté par la première CI de la PR #1 ; CI verte ensuite |
| `de0ef28` | F2 | `NutritionPlanningResult.dailyInputFor` (U10) + test de bout en bout |
| `8311d9f` | Nettoyage | U8 `UserStatistics`, U18 fichier vide, U13 enums jamais émis supprimés (validé) |
| `f72d276` | F1d | `WeekPlan` (semaine de journées actives ou non) + `planWeekPlan` ; U9 tranché : `weekPlanId` conservé |

Décisions du 2 décembre 2026 : `SecondaryNutritionService` est conservé pour plus tard (colonnes nullables sucres, sel, AG saturés dans le schéma) ; le Web lit **directement Supabase** (pas de base locale dans le navigateur).

Tests : core 2, models 8, domain 395, app 1. CI de la PR #1 : verte.

### F3 : couche data locale (branche `feat/f3-data-drift`)

| Commit | Contenu |
|---|---|
| `80c4e65` | Schéma Drift : 16 tables, jours civils en texte, enums par nom, colonnes de synchro (`updatedAt`, `deletedAt`, `version`), clés étrangères ; CI : tests data et vérification du code généré |
| `2f539cd` | `MealRepository` (révocation de la validation manuelle à l'ajout d'un repas, validation refusée si repas) ; **correctif** : horodatages stockés en ISO 8601, sinon relus en heure locale et le jour civil d'une pesée pouvait changer |
| `9f2653a` | `ProfileRepository` : profil, objectifs, verrou optimiste (`ConcurrentModificationException`) pour les marqueurs |
| `64e4ed9` | `MeasurementRepository`, `WeekPlanRepository` (séances multiples) |
| `3d55f79` | `FoodRepository` (cache Open Food Facts, recherche insensible à la casse, code-barres), `RecipeRepository`, `TransitionRepository` |

Tests data : 32 (base SQLite en mémoire). Toutes les suppressions sont logiques, pour être propagées par la future synchronisation.

### F11 : synchronisation Supabase (branche `feat/f11-supabase-sync`, basée sur F3)

Décisions du 2 décembre 2026 : compte **facultatif** (l'app fonctionne en local sans compte), connexion **e-mail + mot de passe et Google**, projet Supabase créé par l'utilisatrice.

| Commit | Contenu |
|---|---|
| `78c009d` | Schéma Postgres miroir, `user_id` sur chaque table, RLS `user_id = auth.uid()`, `server_updated_at` par trigger ; la CI applique la migration sur Postgres 16 et vérifie l'isolation ; CI sur toutes les branches |
| `1fc6838` | `SyncEngine` : tirer puis pousser, dernière écriture gagnante, marqueurs « atteint » monotones, cache Open Food Facts jamais poussé, rattachement des données hors compte ; schéma local v2 (curseurs) |
| `e0207e5` | `SupabaseRemoteStore` (PostgREST, lecture paginée), `docs/SUPABASE.md`, configuration des builds par `--dart-define` |

Tests data : 44 (dont 8 de synchronisation à deux appareils et 4 sur les requêtes PostgREST). Non vérifié : un aller-retour contre un vrai projet Supabase (projet pas encore créé). *Vérifié depuis sur un Supabase local, § 36.*

### Reste à faire

F4–F10 (app : socle Riverpod, écrans, connexion, Open Food Facts) → F12. Questions encore ouvertes : U5 (`NutritionGoalType`), U16 (statut stocké des transitions).

---

## 9. Audit de sécurité (3 décembre 2026)

Périmètre : fichiers actuels **et tout l'historique Git** (toutes les branches, dépôt public), plus la configuration Supabase vue depuis l'extérieur.

| Contrôle | Résultat |
|---|---|
| Clés, jetons, mots de passe, clés privées dans l'historique (Supabase `sb_secret_`/`service_role`, `GOCSPX-`, JWT, AWS, GitHub, Slack, Google API, PEM) | **Aucun.** Seuls des faux positifs : lectures de secrets GitHub dans `release.yml`, exemples `...` dans la doc |
| Fichiers sensibles jamais commités (`.env`, `key.properties`, `.jks`, `local.properties`, `google-services.json`, config Supabase) | **Aucun** |
| Config Supabase locale (`apps/makros_app/config/supabase.json`) | Ignorée par Git ; seul un modèle sans valeurs est versionné |
| Clé Supabase utilisée par l'app | Clé publique (publishable), conçue pour être embarquée ; la sécurité repose sur la RLS |
| RLS sur le vrai projet Supabase | Vérifiée : écriture anonyme refusée (`42501`, HTTP 401), lecture anonyme vide |
| Secret client Google (`GOCSPX-…`) | Uniquement dans Supabase, jamais transmis ni versionné |
| ID clients Google | Non secrets ; ID Web dans la config locale et une variable GitHub |
| Fichiers IDE suivis (`.idea/`, `*.iml`) | Configurations d'exécution Melos, sans chemin ni donnée personnelle |
| Historique : ancien `.dart_tool/package_config.json` | Révèle le nom d'utilisateur Windows et le chemin du cache Pub ; gravité faible, réécriture de l'historique non justifiée |
| **E-mail personnel des commits** | **66 commits publics avec l'adresse Gmail** : à corriger pour les prochains commits (voir `docs/taches-importantes/`) |

Mesures ajoutées :
- `.gitignore` durci (`.env*`, `*.pem`, `*.p12`, `*.key`, `google-services.json`, comptes de service, état de la CLI Supabase, réglages locaux) ;
- **CI : scan gitleaks** de tout l'historique à chaque push (règles par défaut + clé secrète Supabase + secret OAuth Google, `.gitleaks.toml`) ;
- **Dependabot** : mises à jour hebdomadaires des packages Pub et des actions GitHub ;
- liste des actions hors code dans `docs/taches-importantes/README.md`.

---

## 10. Open Food Facts (branche `feat/open-food-facts`, basée sur F11)

Décisions du 3 décembre 2026 : **pas de front pour l'instant** (le début de F4 a été supprimé) ; lot suivant = client Open Food Facts.

| Élément | Contenu |
|---|---|
| `OffProduct` | Fiche → `Food` sans rien inventer : incomplète si nom, kcal, protéines, glucides ou lipides manquent ; valeurs aberrantes à confirmer ; fibres absentes = null ; kJ → kcal ; pour 100 ml si volume ; portion ; nutriments secondaires |
| `OpenFoodFactsClient` | Code-barres (API v2) et recherche (search.openfoodfacts.org), User-Agent, codes-barres validés (clé de contrôle), erreurs typées |
| `OpenFoodFactsService` | Cache local prioritaire (scan hors ligne), recherche locale puis en ligne sans doublon, cache jamais synchronisé |

Vérifié contre la vraie API : l'ancienne recherche `/cgi/search.pl` renvoie une page de maintenance (HTTP 200), d'où le choix du nouveau moteur ; l'API omet l'unité du produit quand `nutriments` est demandé sans `quantity`, ce qui classait les boissons « pour 100 g » (corrigé, revérifié).

Tests data : 62 (dont 18 Open Food Facts).

---

## 11. Cibles du jour figées (branche `feat/daily-target-snapshots`)

Décision du 3 décembre 2026 : **la cible d'un jour est figée dès que ce jour commence** (aujourd'hui compris). Jour futur : recalculé à chaque planification. Jour passé : jamais écrit ; sans cible, il reste « sans cible » plutôt que de recevoir une cible inventée après coup.

| Couche | Contenu |
|---|---|
| models | `DailyTargetSnapshot`, `DailyTargetFreezePolicy` |
| domain | `toSnapshots` (planning → instantanés), `dailyInputFromSnapshot` (instantané → bilan) |
| data | Table `daily_target_snapshots` (schéma v3, migration testée sur une base v2), `DailyTargetRepository` (règle appliquée à l'écriture), synchronisation |
| supabase | Migration `20261203000000_daily_target_snapshots.sql` (RLS, contrainte « invalide = sans macros »), testée en CI ; **à appliquer sur le projet** |

Corrigé au passage : `pubspec.lock` régénéré par Dependabot avec des versions de test incompatibles avec Flutter 3.47.9.

Tests : models 13, domain 397, data 70.

## 12. F12 : export et suppression RGPD (branche `feat/f12-rgpd`)

Décisions du 20 décembre 2026 : suppression par **fonction SQL** (pas d'Edge Function, pas de clé service_role) ; après suppression, **base locale entièrement effacée** ; export des **données actives** seulement ; **un fichier JSON** versionné.

| Couche | Contenu |
|---|---|
| data | `PrivacyService` : `exportData` / `exportJson` (données actives de l'utilisateur, enfants filtrés par leur parent, cache Open Food Facts et colonnes techniques exclus, booléens en JSON), `wipeLocalData` (première installation), `deleteAccount` (distant d'abord ; en cas d'échec, rien n'est effacé localement) |
| data | `AccountRemote` : `SupabaseAccountRemote` (RPC puis déconnexion) et `InMemoryRemoteStore` pour les tests |
| supabase | Migration `20261220000000_delete_my_account.sql` (security definer, `auth.uid()` uniquement, refusée à `anon`) ; la CI vérifie la cascade et que les autres comptes ne sont pas touchés ; **à appliquer sur le projet** |

Reste pour l'app : écrans d'export (enregistrer ou partager le fichier) et de suppression (double confirmation), synchroniser avant d'exporter.

Tests : data 78.

## 13. Repas prévus, MEAL-06 (branche `feat/planned-meals`)

Décisions du 20 décembre 2026 : un repas prévu contient **une recette (portions décimales) et/ou des aliments libres** ; il est rattaché à une **date et un type de repas**, indépendamment du planning sportif ; **un plan reste un plan** : les bilans ne comptent que le journal, et « marquer comme mangé » le copie dans un `Meal` aux valeurs figées ; le plan est **comparé à la cible figée** du jour.

| Couche | Contenu |
|---|---|
| models | `PlannedMeal` (recette et portions vont ensemble, plan vide refusé, `eatenMealId`) |
| domain | `plannedMealMacros` (null si la recette manque : pas de total à moitié), `mealFromPlan` (ingrédients mis à l'échelle des portions puis figés), `planDay` → `PlannedDayResult` (total, plans non comptés, écart avec la cible via `NutritionVariance` ; aucun écart pour un jour invalide A2) |
| data | Tables `planned_meals` et `planned_meal_items` (schéma v4, migration testée sur une base v3), `PlannedMealRepository` (`markEaten` révoque la validation manuelle du jour, `unmarkEaten` supprime le repas du journal, supprimer un plan garde le repas mangé), synchronisation et export RGPD |
| supabase | Migration `20261221000000_planned_meals.sql` (RLS, contrainte recette / portions), testée en CI ; **à appliquer sur le projet** |

Tests : models 17, domain 406, data 88.

## 14. Garde-manger et solveur de quantités (branche `feat/pantry-solver`)

Décisions du 20 décembre 2026 : quantité **facultative**, jamais décomptée ; le solveur vise le **reste du jour** (cible figée − journal − autres repas prévus, ou une part de ce reste) ; priorité **protéines puis calories**, glucides et lipides s'ajustent ; arrondi à **5 g / 5 ml**, demi-portion pour les aliments en portions.

| Couche | Contenu |
|---|---|
| models | `PantryItem` (copie figée de l'aliment, unité g / ml / portion, clé `(userId, foodId)`) |
| domain | `solveQuantities` : moindres carrés bornés pondérés (descente par coordonnées), arrondi puis recherche locale, déterministe ; plafond de 400 g par aliment sans quantité connue ; statut `onTarget` (protéines et calories à ±10 %), `approximate` ou `nothingLeft` ; `toMealItems` pour remplir un repas prévu. `remainingForDay` : reste du jour, plans déjà mangés comptés une seule fois, macros jamais négatives, null pour un jour invalide (A2) |
| data | Table `pantry_items` (schéma v5, migration testée sur une base v4), `PantryRepository` (un aliment par utilisateur, retiré puis rajouté = même ligne), synchronisation entre appareils, export RGPD |
| supabase | Migration `20261222000000_pantry_items.sql` (RLS, quantité ≥ 0), testée en CI ; **à appliquer sur le projet** |

Choix de conception : la clé `(userId, foodId)` évite deux lignes concurrentes quand le même aliment est ajouté sur deux appareils. Les fibres ne sont pas visées par le solveur.

Tests : models 20, domain 420, data 94.

## 15. Recettes faisables (branche `feat/feasible-recipes`)

Domaine seul (`feasibleRecipes`), sans nouvelle table : les recettes viennent de `RecipeRepository.recipes`, le garde-manger de `PantryRepository.items`, la cible de `remainingForDay`.

- Disponibilité par aliment du garde-manger ; **à un ingrédient près** par défaut (`maxMissing: 1`), les manquants sont listés pour les courses.
- Les quantités connues plafonnent les portions (comparaison en g / ml, y compris pour un stock en portions) ; plafond de 3 portions par repas.
- La recette est mise à l'échelle d'un bloc par le solveur (pas d'une demi-portion) : ses proportions ne changent jamais.
- Tri : complètes d'abord, puis statut du solveur, puis écart sur les protéines et les calories.
- `toPlannedMeal` crée le repas prévu aux portions conseillées.

Tests : domain 426.

## 16. Semaine de repas par l'IA (branche `feat/ai-week`)

Back seul, en « apporte ta propre clé » : l'appel part du téléphone vers le fournisseur, sans serveur Makros. Principe : **l'IA propose les plats, l'app calcule les quantités et les macros** avec de vrais aliments.

- **Préférences (USR-04)** : `MealPreferences` (régime, allergies, exclusions, goûts, temps, matériel, portions, budget), table `meal_preferences` synchronisée (schéma v6, migration `20261223000000_meal_preferences.sql`).
- **Prompt et validation (domaine)** : `buildMealPrompt` (données minimales, demande libre non fiable nettoyée et bornée à 500 caractères), `parseMealPlan` (JSON strict ; repas hors créneau, en double, mal formé ou avec un allergène déclaré écartés ; identifiant de garde-manger inconnu ignoré). Référence : `docs/ia/prompt-repas.md`.
- **Clients (data)** : `OpenRouterClient` (sortie `json_schema` stricte, consommation de la clé, connexion OAuth PKCE) et `GeminiClient` (`generateContent` + `responseJsonSchema`). Erreurs typées (`AiFailure`) sans la clé dans les messages.
- **Assemblage (domaine)** : `assembleMeal` relie chaque ingrédient à l'aliment confirmé ou au garde-manger, puis le solveur fixe les quantités (ingrédient ajustable : 0 à 3 × la suggestion, plafonné par le stock ; sinon quantité fixe). Ingrédients sans aliment listés à part.
- **Orchestration (nouveau package `application`)** : `MealGenerationService` : cible par créneau = reste du jour partagé entre les créneaux demandés (créneau ignoré sans cible ou sous 200 kcal), une relance si la réponse est illisible, candidats locaux par ingrédient, recherche Open Food Facts à la demande, régénération d'un plat avec la même cible, enregistrement des repas prévus.

Reste : écrans, coffre sécurisé pour la clé, information RGPD avant le premier appel (voir `docs/taches-importantes`).

Tests : domain 442, data 112, application 4.

## 17. Courses (branche `feat/shopping`)

Back seul. Décisions du 20 décembre 2026 :

- **Génération (SHOP-04)** depuis les repas prévus non mangés d'une période : recettes mises à l'échelle des portions, plus les aliments libres, moins le garde-manger (`shoppingNeeds`, `ShoppingService.generate`).
- **Unités** : cumul par aliment en g ou ml, portions converties si leur taille est connue, sinon ligne en portions à part ; jamais de conversion g ↔ ml. Arrondi au-dessus : 5 g / 5 ml, portion entière. Aliment en stock sans quantité : supposé suffisant et signalé.
- **Garde-manger « sur demande »** : « ranger les courses » ajoute les articles achetés au stock (quantité inconnue ⇒ stock inconnu), une seule fois (`addedToPantryAt`). Le statut d'un article rangé ne change plus.
- **Magasin** : libellé libre par article. L'enum `BuyingPlaceBrand` (SIREN faux, inutilisé) et `Food.buyingPlaceBrandId` (jamais enregistré) sont supprimés, avec accord.
- Articles libres (sans aliment) possibles ; les articles reliés gardent une copie figée des valeurs, pour ranger depuis n'importe quel appareil.
- Tables `shopping_lists` et `shopping_items` synchronisées (schéma v7, migration `20261224000000_shopping_lists.sql`), export RGPD compris. Progression des courses calculée hors articles annulés.

Reste : écrans (alternatives : section 25).

Tests : domain 450, data 118, application 5.

## 18. Favoris et saisie rapide (branche `feat/favorites`)

Back seul. Décisions du 20 décembre 2026 :

- **Favoris (FOOD-04, MEAL-04)** : aliments et recettes. Un aliment favori garde une copie figée de sa fiche, utilisable sur un autre appareil même si elle vient du cache Open Food Facts (non synchronisé). Une recette favorite est une simple marque, dans sa propre table : une étoile ne crée jamais de conflit avec une modification de la recette.
- **Récents (LOG-07)** : calculés à la volée depuis le journal des 30 derniers jours (fréquence, puis récence), avec la dernière quantité pour préremplir. Rien de stocké.
- **Réutiliser un repas (LOG-07)** : copie vers une date et un type de repas, avec les aliments, quantités et valeurs figées d'origine.
- **Recherche** : favoris en tête ; un favori absent de la base locale est proposé depuis sa copie.
- Tables `favorite_foods` et `favorite_recipes` synchronisées (schéma v8, migration `20261225000000_favorites.sql`), export RGPD compris.

Reste : écrans ; repas types épinglés (non retenus pour l'instant).

Tests : domain 453, data 122, application 8.

## 19. Relecture du back (branche `fix/back-review`)

Relecture expert-back du 20 décembre 2026, après les lots 12 à 18. Aucun 🔴.

- 🟠 **Clients IA compatibles Web** : `dart:io` retiré de `meal_ai_client.dart` (les erreurs de socket arrivent déjà en `http.ClientException`).
- 🟠 **Jour local** : `QuickAddService.suggestions` reçoit `today` (l'horloge est en UTC : en France, juste après minuit, elle donnerait la veille).
- 🟠 **Propriétaire des lignes enfants** (Supabase) : les 8 tables enfants pointent sur `(parent_id, user_id)` au lieu de `parent(id)`. Une clé étrangère étant vérifiée hors RLS, un compte connaissant l'identifiant d'une ligne d'un autre pouvait y rattacher les siennes et bloquer la suppression de ce compte. Migration `20261226000000_child_owner_consistency.sql`, test RLS ajouté.
- 🟢 `OpenRouterOAuth.createState()` (valeur `state` aléatoire de l'OAuth) ; `ShoppingRepository.list` en requête ciblée ; contrainte SQL : un article de courses relié à un aliment a protéines, glucides et lipides.
- Ménage : U5 et U16 clos (gardés, U16 documenté), M9 clos. `cupertino_icons` gardé.

## 20. Corps et profil (branche `feat/body-profile`)

Back seul. Décisions du 20 décembre 2026 :

- **Masse musculaire (BODY-03)** : valeur en % ou en kg, telle qu'affichée par la balance, jamais convertie ; tendance calculée par unité. Suivi seulement : n'entre pas dans le calcul des cibles (impédancemétrie peu fiable). La colonne `percentage` devient `value`, plus `unit` (la table n'avait jamais reçu de données).
- **Mensurations (BODY-08)** : taille, hanches, poitrine, cou, bras, avant-bras, cuisse, mollet, en cm ; une ligne par tour mesuré. Tendance par tour (depuis la première mesure et sur 30 jours).
- **USR-02** : un changement de taille, date de naissance, sexe ou niveau d'activité propose un recalcul des cibles (`ProfileService.updateProfile`), sans l'imposer ; prénom et nom ne déclenchent rien.
- Schéma v9, migration `20261227000000_body_measurements.sql`, export RGPD compris.

Reste : écrans ; tableau de bord (BODY-07) ; le recalcul confirmé lui-même dépend du flux de planification de l'app (F2).

Tests : domain 457, data 127, application 9.

## 21. Tableau de bord (branche `feat/dashboard`)

Back seul (BODY-07). Décisions du 20 décembre 2026 :

- **Période** au choix (7, 30 ou 90 jours), jusqu'à hier inclus : aujourd'hui est encore en cours.
- **Jour réussi** : calories et protéines atteintes, d'après les bilans de `DailyNutritionService` sur la cible figée du jour.
- **Jour sans repas** : « non saisi », ni réussi ni manqué ; validé à la main sans repas : « traité », jamais réussi ; sans cible (A2) : à part. Le taux de réussite ne compte que les jours réussis ou manqués.
- **Nutrition** : verdict par jour, taux de réussite, moyennes consommées face aux cibles (jours avec repas et cible), série en cours et meilleure série.
- **Corps** : tendances du poids, de la masse grasse, de la masse musculaire (dans l'unité de la dernière mesure, jamais convertie) et du tour de taille, avec l'écart sur la période.
- Aucune table : tout est calculé à la volée (`nutritionDashboard`, `bodyDashboard`, `DashboardService.build`).

Reste : écrans.

Tests : domain 460, application 10.

## 22. Copie de semaine et projection (branche `feat/week-copy-projection`)

Back seul. Décisions du 20 décembre 2026 :

- **Copie de semaine (NUT-05)** : planning sportif seulement (journées et séances, au même jour de la semaine, nouveaux identifiants). Les cibles ne sont pas copiées : elles sont à recalculer par la planification.
- **Destination** : la semaine en cours ou une semaine à venir ; seuls les jours après aujourd'hui sont copiés (les cibles d'aujourd'hui et des jours passés sont figées, ces journées restent intactes). Des journées déjà planifiées après aujourd'hui sont refusées (`WeekNotEmptyException`), sauf remplacement explicite (`replace: true`).
- **Correctif** : l'unicité `(semaine, date)` des journées compte aussi les lignes supprimées (synchronisation). `WeekPlanRepository.saveWeekPlan` réutilise désormais la ligne stockée à la même date (et une semaine supprimée au même lundi) au lieu d'échouer.
- **Projection (NUT-07)** : à partir de la tendance mesurée des pesées (`WeightProgressService`), jamais du déficit théorique. Date estimée avec une fourchette (±30 % sur la vitesse) ; statuts : pas de cible, données insuffisantes, atteint, en route, trop loin (plus de 2 ans), stable, mauvais sens. Un rythme de perte au-delà de 1 % du poids par semaine est signalé.

Reste : écrans.

Tests : domain 465, data 128, application 16.

## 23. Recalcul des cibles (branche `feat/target-recalculation`)

Back seul (F2). Décisions du 20 décembre 2026 :

- **Poids utilisé** : tendance des pesées (moyenne sur 7 jours), sinon dernière pesée. Il est enregistré avec chaque cible (`weight_kg`, schéma v10) et sert de poids de référence pour proposer un recalcul (NUT-06).
- **Période** : jours restants de la semaine en cours et toute la semaine suivante, avec ou sans planning sportif (sans séance : jours de repos). Aujourd'hui (s'il a déjà une cible) et les jours passés ne changent jamais.
- **Déclencheur** : automatique après une modification ou une copie du planning sportif (`PlanningService.copyWeek` recalcule la semaine copiée) ; proposé puis confirmé après un changement de profil (`ProfileService.updateProfile`) ou quand la tendance s'écarte d'au moins 1 kg du poids utilisé (`TargetService.shouldSuggestRecalculation`).
- **Transition** : une transition en attente ou en cours est appliquée, en écart à la cible de chaque semaine (voir § 24).
- Sans profil, objectif actif ou pesée : rien n'est calculé, la raison est renvoyée.
- Migration `20261228000000_target_weight.sql`.

Reste : écrans (voir `docs/front/a-faire.md`).

Tests : domain 465, data 128, application 20.

## 24. Transitions caloriques (branche `feat/transitions`)

Back seul (GOAL-05). Décisions du 20 décembre 2026 :

- **Départ** : apport réel moyen des 7 derniers jours saisis (au moins 4, sur 28 jours, aujourd'hui exclu), sinon l'ancienne cible (calories avant redistribution sportive).
- **Paliers** : 100 kcal par semaine, à partir de demain (la cible d'aujourd'hui est figée).
- **Proposition** : dès 200 kcal d'écart entre le départ et la cible actuelle ; en dessous, la cible s'applique directement. Confirmée par l'utilisateur, puis `TargetService.startTransition` annule la transition encore active et recalcule les cibles.
- **Transition en écart** (changement du moteur) : la cible calorique inclut la moyenne des séances de la semaine, elle varie donc avec le planning. `NutritionPlanningService.planWeek` n'exige plus que la cible de la transition soit égale à celle de la semaine : il applique l'écart restant (calories de transition − cible de transition) à la cible de chaque semaine. Une transition ne devient plus caduque quand le planning change.

Reste : écrans.

Tests : domain 468, data 128, application 22.

## 25. Alternatives de courses (branche `feat/shopping-alternatives`)

Back seul (SHOP-06). Décisions du 20 décembre 2026 :

- **Sources** : d'abord les aliments déjà connus (favoris, garde-manger, journal des 60 derniers jours, aliments enregistrés dont le nom partage un mot avec l'article), puis Open Food Facts à la demande (`searchOnline`, le produit choisi est lu par `lookupBarcode`).
- **Critère** : même rôle (macro qui apporte le plus de calories : protéines, glucides ou lipides) et même base (100 g ou 100 ml) ; même catégorie d'abord, puis valeurs pour 100 les plus proches (écart en kcal). Un remplaçant d'un autre rôle est refusé, même choisi en ligne.
- **Effet** : l'article passe au remplaçant, « à acheter », quantité équivalente pour la macro principale (arrondie au-dessus à 5 g ou 5 ml). Les aliments libres des repas prévus non mangés de la période de la liste passent aussi au remplaçant (quantité arrondie au gramme). Les recettes ne changent pas : les repas prévus qui en dépendent sont signalés. Portions de taille inconnue : aliment laissé et signalé.
- Aucune table ni migration.

Reste : écrans ; catégories Open Food Facts non importées (`Food.foodCategory` rarement rempli, le tri se fait alors sur les macros).

Tests : domain 472, data 128, application 24.

## 26. Relecture « coach nutrition et sport » (branche `fix/coach-review`)

Corrections demandées le 20 décembre 2026 après la relecture critique des règles nutritionnelles. Back seul.

**Garde-fous de santé**
- Plancher calorique : la cible ne descend jamais sous la dépense de repos, ni sous 1 200 kcal (femme) ou 1 500 kcal (homme) ; signalé par `floorApplied`. S'applique aussi aux jours d'une transition.
- Déficit plafonné à 25 % (au lieu de 30 %), surplus à 20 % (au lieu de 30 %). Défauts inchangés : −15 % et +10 %.
- Calculs réservés aux adultes (18 ans et plus) : refus dans le moteur, raison `underage` dans `TargetService`.
- Grossesse ou allaitement (`UserProfile.pregnantOrBreastfeeding` ; schéma v11 et migration `20261229000000_profile_pregnancy.sql`, qui portent aussi le diet break) : aucun déficit (`deficitBlocked`), recalcul proposé quand le champ change.

**Précision des besoins**
- Dépense mesurée (`measureExpenditure`) : apport saisi moyen sur 28 jours (au moins 14 jours complets) moins la pente des pesées (au moins 8 sur 14 jours) × 7 700 kcal/kg. Le maintien estimé est corrigé de l'écart, borné à ±15 % (`maintenanceCorrectionKcal`). Une sous-déclaration régulière est absorbée, puisque la cible reste cohérente avec ce qui est saisi. Un plateau en sèche est ainsi corrigé automatiquement au recalcul.
- Séances : seuls 75 % de la dépense estimée sont comptés ; MET de la musculation abaissés (3,0 / 3,5 / 5,0 au lieu de 3,5 / 5,0 / 6,0).
- Obésité (IMC > 30) : protéines et lipides calculés sur un poids ajusté (poids à IMC 25 + 40 % de l'excédent), pour éviter des apports irréalistes.

**Transitions**
- Départ : journées incomplètes ignorées (moins de la moitié de la cible), et jamais sous le plancher (`raisedToMinimum`).
- Transition vers moins de calories marquée facultative (`TransitionProposal.lowering`) ; recommandée pour remonter après une sèche.

**Diet break** (demande du 20 décembre 2026)
- Sèche seulement : si la pente des pesées des 21 derniers jours montre une perte de moins de 0,1 kg par semaine (au moins 6 pesées sur 14 jours), l'app fait un constat (`detectCutStall`) et propose un diet break.
- Accepté : 10 jours au maintien dès demain (`UserGoal.dietBreakStartDate`, prioritaire sur une transition), répartition des macros de la sèche conservée, puis retour à la sèche. Aucun nouveau constat avant 3 semaines de pesées après la fin. Rien en grossesse ou allaitement.

**Bilans**
- Jour réussi : tolérance des calories portée à ±10 % (au lieu de ±5 %), plus réaliste face aux erreurs d'étiquetage et de saisie.
- Fibres : moyenne et repère de 30 g par jour au tableau de bord (`fiberGoalReached`), inconnues si une étiquette n'en donne pas.

**Alternatives de courses**
- Catégorie différente exclue quand les deux sont connues ; écart de macros maximal de 150 kcal pour 100 (un saumon ne peut plus devenir de l'huile) ; écart de calories des repas modifiés signalé (`caloriesDeltaKcal`).

**Gardé tel quel** (décision du 20 décembre 2026) : la projection du poids suit la sèche ou la prise de masse ; le front rappelle qu'elle est indicative, jamais un objectif ni une source de culpabilité. Suivi des charges : ajouté ensuite (§ 27).

Reste : écrans (voir `docs/front/a-faire.md`).

## 27. Suivi des charges en musculation (branche `feat/strength-log`)

Demandé le 20 décembre 2026, après la relecture coach (§ 26). Back seul.

- **Saisie** : une séance réalisée (`Workout`) contient des séries (`WorkoutSet`) : exercice en nom libre (regroupé sans tenir compte de la casse ni des espaces), répétitions (1 à 1 000), charge en kg (0 au poids du corps), ressenti RPE facultatif (1 à 10).
- **Lien avec le planning** facultatif : `plannedSessionId` doit désigner une séance prévue le même jour (vérifié par `StrengthService.logWorkout`). Simple référence, sans clé étrangère : remplacer le planning n'efface pas l'historique.
- **Progression** (`strengthProgress`) : meilleure charge par exercice, puis plus de répétitions à charge égale (un exercice au poids du corps progresse en répétitions) ; meilleure série de chaque séance pour la courbe.
- **Constat neutre** (`strengthStalls`) : aucun record depuis 21 jours alors que l'exercice a été travaillé au moins 3 fois sur cette période. Pistes : semaine allégée, autre plage de répétitions, récupération (sommeil, protéines). En sèche (`duringCut`), le constat rappelle que garder ses charges est déjà un bon résultat. Un exercice arrêté ne donne pas de constat.
- **Données** : Drift v12 (`workouts`, `workout_sets`), migration `20261230000000_workouts.sql` (RLS, série liée au compte de sa séance, contraintes de bornes), export RGPD (`workout_sets` rattachées par leur séance), suppression du compte en cascade.

## 28. Relecture expert-back (branche `fix/back-review-2`)

Relecture du 20 décembre 2026 des lots § 20 à 27 (cibles, transitions, dépense mesurée, diet break, alternatives, suivi des charges). Aucun 🔴.

| # | Gravité | Problème | Correctif |
|---|---|---|---|
| 1 | 🟠 | Pendant un diet break, le poids remonte (eau, glycogène) : la dépense mesurée baissait à tort le maintien, jusqu'à −15 % | Dépense non mesurée si la période de 28 jours touche un diet break ou les 7 jours qui suivent (`dietBreakDistortsWeights`) ; le maintien reste estimé |
| 2 | 🟠 | Une ancienne séance devenait impossible à modifier si sa séance prévue avait disparu du planning | Rattachement vérifié seulement s'il change (séance prévue ou jour) |
| 3 | 🟠 | `WorkoutRepository.workouts` chargeait tout l'historique puis filtrait en mémoire | Filtre par date en SQL (index `user_id, date`) ; ajout de `workout(userId, id)` |
| 4 | 🟢 | Une transition pouvait être proposée en plein diet break | Raison `TargetRecalculationSkip.dietBreak` |
| 5 | 🟢 | Diet break proposé alors que la sèche finit avant ses 10 jours | Non proposé |
| 6 | 🟢 | Règle de record écrite deux fois | Une seule fonction |
| 7 | 🟢 | Une requête par série à l'enregistrement | Gardé : même schéma que les courses, négligeable à cette taille |

## 29. Avertissement médical et information avant l'IA (branche `feat/disclaimers`)

Décisions du 20 décembre 2026. Back seul ; bloquant pour la production (`docs/taches-importantes/README.md`).

- **Avertissement médical** (`medicalDisclaimerText`, version `medicalDisclaimerVersion`) : estimations, pas un avis médical, conseil d'un médecin ou d'un diététicien en cas de maladie, traitement, grossesse ou allaitement, trouble du comportement alimentaire.
- **Accord daté et versionné** (`Consent`, table `user_consents`, Drift v13, migration `20261231000000_user_consents.sql`) : enregistré même sans profil (montré dès l'accueil), synchronisé et exporté. Un nouveau texte (version supérieure) redemande l'accord.
- **Blocage** : sans accord sur la version actuelle, aucune cible n'est calculée (`TargetRecalculationSkip.disclaimerNotAccepted`) ; journal et pesées restent utilisables.
- **IA** : information par fournisseur (`aiDataNoticeText` : données envoyées, jamais nom, e-mail, poids ni âge ; conditions de Gemini gratuit ou d'OpenRouter). Accord gardé sur le téléphone comme la clé (`AiConsentStore`, à implémenter par le front avec le coffre sécurisé), jamais synchronisé. Sans accord, `MealGenerationService` refuse tout appel (`AiConsentRequiredException`), avant l'envoi du prompt.
- `MealAiClient.provider` (`AiProvider.gemini`, `openRouter`).

## 30. Accord sur la politique de confidentialité (branche `feat/privacy-consent`)

Décisions du 20 décembre 2026. Back seul.

- `ConsentKind.privacyPolicy`, même mécanisme que l'avertissement médical (§ 29) : accord daté et versionné, synchronisé et exporté. La version actuelle de chaque texte est portée par `ConsentKind.currentVersion` (`Consent.isCurrent`).
- **Blocage de la synchronisation** : `SyncEngine.sync` reçoit d'abord (un nouvel appareil récupère l'accord donné ailleurs), puis refuse d'envoyer sans accord sur la version actuelle (`PrivacyPolicyNotAcceptedException`). L'app reste utilisable en local. Accepté avant l'inscription avec l'identifiant local, l'accord suit les données au compte (`adoptLocalData`).
- **Adresse de la page** : configuration de build `PRIVACY_POLICY_URL` (exemple de config, `release.yml` via la variable GitHub du même nom), lue par `privacyPolicyUrl` ; null tant qu'elle n'est pas fournie.
- Migration `20270101000000_privacy_consent.sql` : contrainte `kind` étendue.

## 31. Ménage U8–U15 et repères secondaires (branche `chore/cleanup-u8-u15`)

Décisions du 20 décembre 2026. Back seul.

- **Ménage** : U8, U11, U13 et U18 étaient déjà supprimés ; U9 est gardé (`WeekPlan` persisté). Le tableau de la phase 2 est mis à jour.
- **U15 branché** : `secondaryIntake` (domaine) donne, par jour saisi sur la période du tableau de bord, la moyenne de sel, sucres, graisses saturées et fibres, comparée aux repères de `SecondaryNutritionConfig` (sel 5 g et graisses saturées 10 % des calories selon l'OMS, fibres 30 g selon l'ANSES). Sans jugement : un constat (`NutritionComparison`).
- **Sucres** : les étiquettes donnent les sucres totaux ; le repère de l'OMS porte sur les sucres libres. Moyenne affichée sans repère.
- **Couverture** : part des calories dont la valeur est connue. Sous 80 %, pas de moyenne ; au-dessus, la moyenne est un minimum.
- **Fibres** : un seul repère (`SecondaryNutritionConfig.fiberGrams`), repris par `NutritionDashboard.fiberGoalGrams` (fin du doublon).
- **Copie figée** : `MealItem.secondaryPer100` (sucres, graisses saturées, sel pour 100) copié depuis l'aliment, comme les macros, et recopié dans les favoris, repas prévus, alternatives de courses et repas proposés par l'IA. Drift v14 (colonnes sur `meal_items`, `recipe_ingredients`, `planned_meal_items`) et migration `20270102000000_secondary_nutrients.sql`.
- `Dashboard.secondary` (application) expose le résumé.

## 32. Relecture sécurité (branche `fix/security-review`)

Décisions du 20 décembre 2026. Back seul.

- **Déjà solide** : RLS « propriétaire » sur toutes les tables, tables enfants liées au même utilisateur, `delete_my_account` réservée aux connectés (`security definer`, chemin figé), clé publique seule dans l'app, clés IA jamais journalisées, délais sur les appels réseau, code-barres vérifié.
- 🔴 **Pagination de la synchro** : tri par heure serveur puis clé primaire. Les lignes d'un même lot ont la même heure ; sans départage, une ligne pouvait être sautée entre deux pages, et perdue.
- 🟠 **Marge de relecture** (`SyncEngine.pullOverlap`, 2 minutes) : l'heure serveur est celle du début de l'écriture ; une écriture validée après une plus récente déjà reçue était manquée. Les lignes de la marge sont réappliquées sans effet et non comptées.
- 🟠 **Prompt IA** : préférences, noms d'aliments et plats à éviter nettoyés comme la demande libre (une ligne, délimiteurs et séparateurs retirés), 100 caractères par valeur et 30 valeurs par liste.
- 🟢 **`set_server_updated_at`** : chemin de recherche figé (migration `20270103000000_trigger_search_path.sql`), vérifié en CI.
- Test : l'accord de confidentialité des tests est daté avec une horloge fixe (il était renvoyé à chaque synchro, car plus récent que les horloges simulées).
- **Reste côté front et configuration** : UUID aléatoires, coffre sécurisé pour les clés IA, sauvegarde Android, protections de Supabase Auth (`docs/front/a-faire.md`, `docs/taches-importantes/`).

## 33. Dependabot et interrupteur de connexion par e-mail (branche `chore/dependabot-email-flag`)

Décisions du 20 décembre 2026.

- **Dependabot** : les mises à jour hebdomadaires existaient déjà (`.github/dependabot.yml`). Alertes de vulnérabilité et correctifs de sécurité automatiques activés sur le dépôt.
- **`emailSignInEnabled`** (application, `--dart-define=EMAIL_SIGN_IN`, variable GitHub du même nom, éteint par défaut) : la connexion par e-mail reste masquée tant que l'écran de connexion n'existe pas (SMTP Brevo branché le 30 décembre 2026, domaine `makros.me`). L'interrupteur ne fait que masquer l'option ; la vraie barrière est le fournisseur *Email* de Supabase.

## 34. Import des séances Garmin, fichiers FIT (branche `feat/fit-import`)

Décisions du 30 décembre 2026. Back seul.

- **Lecture** (`FitStrengthFile`, data) : fichier `.fit` d'origine exporté de Garmin Connect. Décodeur minimal sans dépendance (en-tête, somme de contrôle, bornes vérifiées) ; seules les séries, les noms d'exercices et la date sont lus, jamais la position ni la fréquence cardiaque. Le jour est celui de la montre.
- **Aperçu avant enregistrement** (`FitImportService.preview`, application) : rien n'est écrit. Séries sans répétition et échauffements écartés (`ignoredSets`). Séries à vérifier (`warnings`) : exercice non nommé, charge absente, charge sous la moitié de la médiane de l'exercice (série légère, ou mauvais exercice choisi sur la montre). La séance corrigée passe ensuite par `StrengthService.logWorkout`.
- **Doublons** : identifiant de séance dérivé de l'utilisateur et du fichier ; à défaut, même contenu le même jour (`existing`). Réimporter remplace la séance, y compris les corrections : le front doit demander avant.
- Aucune table ni migration. Tests sur un fichier fabriqué : aucune séance réelle dans le dépôt.
- **Garmin automatique** (clé API personnelle) : réservé à la version personnelle du projet, conditions de Garmin (données de son propre compte, usage personnel). Les autres utilisateurs importent leur fichier ; pas et activités par Health Connect. À faire.

Reste : écrans, export `.zip` de Garmin à décompresser côté app, connexion par clé, Health Connect.

## 35. Repères par exercice, saisie manuelle et chrono de repos (branche `feat/fit-import`)

Décisions du 30 décembre 2026. Back seul.

- **Pas d'objectif de séance** : jugé inutile et pesant. L'app montre des repères, elle ne prescrit rien.
- **Repères** (`exerciseOverview`, `StrengthService.overview`) : la dernière séance série par série (charge et répétitions, séance en cours exclue) et la charge la plus lourde de la période avec ses répétitions. Période glissante, 30 jours par défaut.
- **Courbe par exercice** (`strengthCurve`, `StrengthService.curve`) : un point par séance ; charge par défaut, avec les répétitions de la meilleure série, ou répétitions au poids du corps. Au choix : répétitions, volume, maximum estimé (Epley, séries de 12 répétitions au plus).
- **Réglages** (`ExerciseSettings`, table `exercise_settings`, Drift v15, migration `20270104000000_exercise_settings.sql`) : repos (2 min), période, courbe ; généraux, puis par exercice. Synchronisés et exportés.
- **Saisie manuelle** (`logSet`, `removeSet`) : ajoute, corrige ou retire une série ; séance créée au besoin, chaque série enregistrée aussitôt, repos à lancer renvoyé.
- **Chrono** (`RestTimer`) : calculé depuis l'heure de fin, donc juste en arrière-plan ; pause, reprise, ajout ou retrait de temps. L'affichage, le son et la notification sont à faire côté app.

Reste : écrans, notification de fin de repos, migration à appliquer sur le projet Supabase.

## 36. Fiabilité : séries, rattachement, exercices renommés (branche `fix/series-et-rattachement`)

Décisions du 30 décembre 2026. Back seul.

- 🔴 **Séries perdues** : deux appels simultanés à `logSet` lisaient la même séance, et le dernier effaçait la série de l'autre. Lecture et écriture se font maintenant d'un seul tenant (`WorkoutRepository.atomically`), aussi pour `removeSet` et `logWorkout`.
- 🔴 **Rattachement au compte** (`adoptLocalData`) : échouait si le compte avait déjà la même donnée en local (accord, profil, réglage, cible du jour, favori, garde-manger). La plus récente est gardée.
- 🔴 **Même semaine ou même jour planifié sur deux appareils** : les identifiants différents violaient l'unicité et bloquaient la synchronisation. La version déjà sur le serveur est gardée ; l'autre, jamais envoyée, est abandonnée. Même règle au rattachement.
- **Renommer ou fusionner un exercice** (`StrengthService.renameExercise`) : tout l'historique est renommé et les réglages sont réunis (ceux du nom d'arrivée priment). La fusion est définitive. L'ancien nom est retenu (`renamed_to`, Drift v16, migration `20270105000000_exercise_renames.sql`) : les imports Garmin suivants utilisent le nouveau.
- **Aller-retour réel vérifié** : sur un Supabase local (vraies migrations, Auth, PostgREST, RLS), les 30 tables passent d'un appareil à l'autre à l'identique ; suppression, isolation entre comptes et rattachement testés. Test rejouable : `docs/SUPABASE.md`. Non vérifié : une synchronisation complète sur le projet en ligne.

Migrations 20270104 et 20270105 appliquées sur le projet en ligne (colonnes vérifiées). Reste : écrans.

## 37. Profil et objectifs (branche `feat/profil-objectifs`)

Décisions du 2 janvier 2027. Maquette : `docs/front/maquette-profil.html`.

- 🔴 **Maintien sous-estimé** : les anciens coefficients donnaient environ 1 900 kcal à une personne qui se maintient à 2 300. Nouveaux coefficients hors sport : 1,40, 1,50, 1,60, 1,70 et 1,80. Le sport s'ajoute toujours à part.
- **Maintien connu** (`maintenanceKcal`) : s'il est indiqué, il remplace l'estimation, sport compris. La correction mesurée avec les repas et les pesées reste bornée à 15 %.
- **Sport habituel** : saisi dans le parcours, écrit dans la semaine en cours ; la dernière semaine planifiée est répétée tant qu'aucune autre n'est saisie.
- **Cible variable selon le sport** (`variesWithSport`, actif par défaut) : désactivée, la même cible tous les jours, pour le même total par semaine.
- **Répartition** : protéines et lipides en g/kg, réglables ; les glucides prennent le reste.
- **Garde-fous** : perte de poids refusée sous un IMC de 18,5, et poids visé refusé s'il passe dessous ; grossesse ou allaitement : maintien ; moins de 18 ans : pas de cible ; plancher de calories appliqué chaque jour.
- **Changements** : valables dès demain, la cible du jour reste figée. Changement d'objectif possible par paliers.
- **Sources** : études citées dans l'app ; Lucas Gouiffes est crédité comme inspiration, sans affiliation.
- Schéma Drift v17, migration `20270106000000_profile_goal_settings.sql`.

Parcours complet vérifié sur émulateur Android. Migration appliquée en ligne et vérifiée le 2 janvier 2027. Reste : essai sur téléphone.

## 38. Mes repas (branche `feat/saisie-quotidien`)

Décisions du 2 janvier 2027. Maquette : `docs/front/maquette-repas.html`.

- **Un seul écran par jour** : « Mes repas » remplace « Aujourd'hui » et « Semaine de repas ». Ce qui était noté aujourd'hui n'apparaissait pas dans la semaine, car le journal et les prévisions sont deux stockages distincts. Ils le restent, mais sont lus et affichés ensemble ; un repas prévu puis mangé n'apparaît qu'une fois.
- **Prévu ou mangé** : un ajout à un jour à venir est prévu ; aujourd'hui, il est mangé sauf si « Déjà mangé » est désactivé ; un jour passé, il est mangé. Un repas prévu jamais marqué comme mangé reste prévu et n'est pas compté.
- **Prévoir plusieurs aliments** crée un repas prévu par aliment, pour que chacun se marque seul comme mangé.
- **Modifier un plat prévu** le détache du plat enregistré, pour ce jour seulement.
- **Semaine** : une bande par repas, entière s'il est mangé, à moitié s'il est prévu.
- **Ajout** : aliments mangés ces 30 derniers jours d'abord, avec leur dernière quantité ; chercher porte sur tous les aliments ; un plat se trouve aussi par ses aliments.
- **Corriger un aliment** (`FoodEditService`) : la correction suit dans le favori, le garde-manger, les plats enregistrés et les repas prévus à partir d'aujourd'hui, jamais dans les repas mangés. Une fiche Open Food Facts corrigée reste sur le téléphone : le cache n'est pas synchronisé.

Aucune table ni migration.
