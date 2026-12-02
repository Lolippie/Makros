# Makros — Rapport technique et état d'avancement

**Version documentaire : 2 décembre 2026**
**Périmètre :** application Flutter Web et Android, logique métier, modèles, tests et intégration.
**Référence :** le dépôt Git (branche `main`). Les archives `.zip` des versions précédentes ne font plus foi.

## 1. Synthèse

Makros est une application de suivi nutritionnel et sportif, à usage personnel et gratuit, alimentée par Open Food Facts. Elle a vocation à être partagée ensuite avec d'autres personnes. Le moteur métier est indépendant de l'interface et de la persistance.

**État vérifié le 2 décembre 2026 :**

| Couche | Package | État |
|---|---|---|
| Modèles | `makros_models` (`packages/models`) | Modélisé, `dart analyze` sans erreur |
| Moteur métier | `makros_nutrition` (`packages/domain`) | ~3 200 lignes, **387 tests réussis**, `dart analyze` sans erreur |
| Données | `makros_data` (`packages/data`) | Vide (pubspec seul) |
| Transverse | `makros_core` (`packages/core`) | Vide (pubspec seul) |
| Application | `makros_app` (`apps/makros_app`) | Gabarit Flutter par défaut (compteur) |

Le moteur métier est mûr. Les prochains jalons sont la persistance hors ligne avec synchronisation, puis l'interface.

### Décisions prises le 2 décembre 2026

| Sujet | Décision |
|---|---|
| Persistance | Local d'abord avec synchronisation : **Drift (SQLite) + Supabase** |
| Échéance | Projet ESGI, échéance lointaine : finir le domaine proprement avant l'UI |
| Bornes masse grasse | **3–60 %** (configuration V5), appliquées dans le code |
| Tolérance poids 1 kg | **Affichage seulement** (« proche de la cible ») ; le marqueur historique exige d'atteindre ou de dépasser la cible. Code à adapter (§ 6) |
| Meal / Recipe | **Deux types distincts** : Meal = repas consommé (occurrence datée) ; Recipe = ensemble d'ingrédients formant un plat consommable, ajoutable à un Meal |
| Modèle de transition | `nutrition_transition.dart` (statut `cancelled`) est le seul modèle. L'ancien doublon `nutritional_transition.dart` (statut `paused`, champ `direction`) a été supprimé (§ 4.3) |

## 2. Architecture et environnement

Monorepo Dart/Flutter, workspace pub (`pubspec.yaml` racine) et scripts Melos.

```text
apps/makros_app/      # makros_app      — interface Flutter Web / Android
packages/
  models/             # makros_models   — entités, enums, validation métier
  domain/             # makros_nutrition — services purs, config, résultats, exceptions
    lib/nutrition/    #   énergie, macros, transition, planning, bilans
    lib/progress/     #   poids, masse grasse, objectifs
  core/               # makros_core     — utilitaires transversaux (vide)
  data/               # makros_data     — repositories, Drift, synchro Supabase (à faire)
```

Attention : le dossier `packages/domain` contient le package nommé `makros_nutrition`. Les imports utilisent le nom du package (`package:makros_nutrition/...`).

Principes : dépendances orientées vers les modèles, aucune persistance ni I/O dans les services, configuration explicite, résultats typés, pas d'heure système implicite ni d'état global.

Scripts Melos : `run:web`, `run:android`, `build:web`, `build:android`, `analyze`, `test:dart`, `test:flutter`, `test`.

`.dart_tool/` et `build/` sont désormais ignorés par Git (`.gitignore` racine).

## 3. Inventaire des modèles (`makros_models`)

| Domaine | Fichiers | Remarques |
|---|---|---|
| Identité | `User`, `UserProfile`, enums (`Gender`, `ActivityLevel`…) | |
| Objectifs | `UserGoal`, `UserGoalValidation`, `FieldUpdate`, `MeasurementMethodNormalizer` | |
| Historique corporel | `WeightHistory`, `BodyFatHistory`, `MuscleMassHistory` | Le modèle de masse musculaire existe, mais aucun service ne l'exploite |
| Alimentation | `Food`, `Macros`, `FoodCategory`, `NutritionalCategory`, `SecondaryNutrients`, `MealItem`, `Meal`, `MealType`, `DailyMeal`, `NutritionVariance`, `DailyNutritionValidation` | |
| Transition | `NutritionTransition` | Seul modèle de transition |
| Recettes | `RecipeStep` | **Pas encore de classe `Recipe`** (voir décision Meal/Recipe) |
| Activité | `PlannedActiveDay`, `SportType` | Une séance par jour |
| Courses | `ShoppingItem`, `ShoppingList`, `ShoppingItemStatut` | |
| Enseignes | `BuyingPlaceBrand` (nom + liste de SIREN) | **Non exporté** par `models.dart` |
| Statistiques | `UserStatistics` | **Non exporté** par `models.dart` |

Le dossier `recepie/` et le fichier `recepie_step.dart` ont une faute de frappe (« recipe »). À renommer au moment de créer `Recipe`.

### Préparer les modèles à la synchronisation

Le choix « local d'abord » avec Supabase implique, pour chaque entité synchronisée :

- **identifiants générés côté client** (UUID v4/v7). Les `id` sont déjà des `String`, c'est compatible ;
- **`updatedAt` et un numéro de version** pour détecter les conflits ;
- **suppression logique** (`deletedAt`) pour qu'une suppression faite hors ligne puisse être propagée ;
- **une règle de conflit par type de donnée** : la dernière écriture gagne pour un repas ou une mesure ; un marqueur « objectif atteint » ne doit jamais être annulé par une synchronisation (union / jamais de retour à `false`).

Le domaine n'a pas à changer : ces métadonnées peuvent vivre dans les tables Drift et les mappers de `makros_data`.

## 4. Moteur énergétique et planification (`lib/nutrition`)

### 4.1 NutritionCalculatorService

Calcule le métabolisme de repos avec la formule de Mifflin–St Jeor : `REE = 10 × poids(kg) + 6,25 × taille(cm) − 5 × âge + s`, avec s = +5 ou −161. La base énergétique est `REE × facteur d'activité hors sport`. La dépense sportive nette vaut `(MET − 1) × 1,05 × poids × durée (h)`. Les séances sont agrégées sur 7 jours, puis l'ajustement de phase est appliqué : négatif en cut, positif en bulk, nul en maintenance. Le résultat est une estimation, pas une mesure ni une prescription médicale.

### 4.2 MacroCalculatorService et SecondaryNutritionService

Répartit les calories entre protéines, glucides et lipides, avec les fibres et nutriments secondaires dans `SecondaryNutritionService`. Les statuts `valid`, `warning` et `invalid` distinguent un plan utilisable d'un plan impossible. Les deux services ont désormais leurs propres fichiers de test.

### 4.3 NutritionTransitionService

Fait passer progressivement des calories initiales aux calories cibles, par paliers. Le modèle porte les statuts `pending`, `inProgress`, `completed` et `cancelled`, avec les dates `completedAt` et `cancelledAt`.

**Idée conservée de l'ancien doublon supprimé :** un statut `paused` (suspendre une transition puis la reprendre) et un champ `direction`, qui se déduit de calories initiales et cibles. Si la pause devient une fonctionnalité, il faudra l'ajouter à l'enum existant, avec `pausedAt`, et définir son effet sur `calculateCaloriesAtDate` (gel du palier, décalage des dates suivantes).

### 4.4 Planning hebdomadaire et redistribution selon l'activité

- `NutritionPlanningService` : orchestre le calcul, la transition et `NutritionTargetDistributionService` pour une semaine de 7 jours civils consécutifs. Il rejette les doublons de date et vérifie la cohérence des calories de séance (tolérance relative 1e-9).
- `NutritionActivityRedistributionService` (nouveau, non commité) : redistribue un budget hebdomadaire existant selon un score d'activité (durée, intensité), sans recalculer les besoins. Il a sa propre config, son exception et son résultat, et est couvert par des tests dédiés.

Décision A2 (conservée) : une journée déjà insuffisante reste visible en `invalid`, avec des macros `null` et les causes du calculateur. Elle ne doit pas perdre davantage de calories. Si la contrainte ne peut pas être tenue, la redistribution de la semaine est neutralisée.

**À clarifier :** le service de redistribution précise qu'il « ne doit pas être appliqué après un autre mécanisme de redistribution sportive ». Il faut documenter qui, du planning (via `NutritionTargetDistributionService`) ou de la redistribution par activité, est la voie officielle, et empêcher qu'on applique les deux.

## 5. Bilans nutritionnels quotidiens et hebdomadaires

Composants : `DailyNutritionService`, `DailyNutritionGoalEvaluator`, `WeeklyNutritionService`, `NutritionMacrosValidator`, `NutritionCalendar`, `DailyNutritionConfig`, `DailyNutritionValidation` (modèle).

Contrats métier (inchangés) :

- Un jour sans repas a une consommation **inconnue**, pas zéro ; écarts et verdict sont `null`.
- Une validation manuelle sans repas signifie « journée traitée », pas « objectifs atteints ». Elle compte dans la couverture, pas dans la réussite.
- L'ajout d'un repas prime sur une validation manuelle obsolète, que le repository devra révoquer.
- Les jours futurs et le jour courant sans repas ne dégradent pas la couverture.
- Les fourchettes calories/glucides/lipides restent `pending` avant la clôture du jour, sauf dépassement. Les minimums protéines/fibres peuvent être atteints pendant la journée.
- Aucun écart ne modifie les cibles des jours suivants : le bilan est informatif.

## 6. Suivi du poids et des objectifs (`lib/progress`)

### WeightProgressService

Compare deux fenêtres consécutives de jours civils : moyennes journalières, puis moyennes de fenêtre. La variation hebdomadaire vaut `7 × différence / écart entre centres`. Le service contrôle la fraîcheur, les doublons et les bornes plausibles configurables. La variation est descriptive, pas une prédiction.

### GoalProgressService — écart avec la décision du 2 décembre

Le code actuel (`goal_progress_service.dart`) renvoie `WeightGoalState.reached` dès que l'écart est **dans la tolérance de 1 kg**, et `UserGoalProgressService` s'appuie sur cet état pour `shouldMarkWeightAchieved`.

Décision : la tolérance de 1 kg sert **seulement à l'affichage**. Modification à faire :

- ajouter un état d'affichage distinct (par exemple `near`) quand l'écart est dans la tolérance mais que la cible n'est pas atteinte ;
- poser le marqueur historique seulement si la cible est atteinte ou dépassée dans le sens de la phase (cut : poids ≤ cible + epsilon ; bulk : poids ≥ cible − epsilon) ;
- maintenance : aucun marqueur automatique (inchangé) ;
- adapter les tests de `goal_progress_service` et `user_goal_progress_service`.

### UserGoal

Les objectifs de poids et de masse grasse sont indépendants. Une modification réelle d'une cible réinitialise seulement son propre historique. La normalisation de la méthode de mesure ignore la casse, les espaces et les accents. `repairHistory`, `markAchieved` (idempotent) et `close` sont en place. Les anomalies exposent `isHistorical`, `isBlocking` et leurs portées (`affectsWeight`, `affectsBodyFat`, `affectsNutritionConfig`, `affectsIdentityOrPeriod`).

### UserGoalProgressService

Il orchestre le poids et la masse grasse avec des résultats et des erreurs indépendants (`bodyFatProgress` / `bodyFatError`), et expose `shouldMarkWeightAchieved` et `shouldMarkBodyFatAchieved`. La persistance des marqueurs relève de la couche data, avec contrôle de version (voir la règle de conflit au § 3).

## 7. Masse grasse

### BodyFatProgressService

Analyse une seule méthode de mesure : explicite, inconnue explicite, implicite si elle est unique, ou la plus récente en mode exploratoire. Les méthodes mixtes implicites lèvent une exception. Les moyennes sont calculées par jour puis par fenêtre, et la fraîcheur est séparée du statut descriptif.

**Configuration par défaut (V5, appliquée le 2 décembre 2026) :**

| Paramètre | Valeur |
|---|---:|
| Fenêtre | 28 j |
| Jours de mesure min. | 3 |
| Étendue min. | 7 j |
| Fraîcheur max. | 14 j |
| Seuil stable | 0,5 point |
| Fraction centres | 0,5 |
| Tolérance objectif | 1 point |
| Epsilon | 1e-9 |
| Bornes plausibles | **3–60 %** |

Les bornes sont des contrôles de saisie, pas des seuils cliniques. Des tests vérifient le rejet de 2,9 % et 60,1 % et l'acceptation de 3 % et 60 %.

### BodyFatGoalProgressService

États : `inactive`, `invalidGoal`, `noTarget`, `noMeasurementMethod`, `noAnalysis`, `insufficientData`, `stale`, `notReached`, `reached`.
- **Cut :** l'atteinte s'affiche sous cible + tolérance ; le verrou historique exige d'être sous la cible + epsilon.
- **Bulk :** la cible est un plafond, sans verrou.
- **Maintenance :** la cible est atteinte si la distance absolue reste dans la tolérance, sans verrou.

Une atteinte historique reste acquise même si l'analyse devient périmée.

## 8. Qualité, tests et risques

**État au 2 décembre 2026 :** `dart analyze` ne signale aucune erreur sur `makros_models` et `makros_nutrition`. `dart test` réussit les **387 tests** de `makros_nutrition` (nutrition, progression, intégration, UserGoal).

| Priorité | Risque | Action |
|---|---|---|
| P0 | Travail non commité (planning refactoré, redistribution par activité, nouveaux tests, suppression des anciens tests A2) | Commiter par lot cohérent |
| P0 | Marquage du poids dans la tolérance de 1 kg | Appliquer la décision du § 6 |
| P0 | Deux mécanismes de redistribution | Désigner la voie officielle (§ 4.4) |
| P1 | Pas de couche data | Drift + Supabase, file de synchronisation, règles de conflit (§ 3) |
| P1 | Modèles non exportés ou incomplets | Exporter `BuyingPlaceBrand` et `UserStatistics`, ou les supprimer ; créer `Recipe` |
| P1 | Calendriers multiples : `NutritionCalendar` **et** `utils/civil_calendar.dart`, plus des conversions `DateTime.utc(y, m, d)` recopiées dans 5 services | Garder un seul helper (idéalement dans `makros_core`) et l'utiliser partout |
| P1 | Données manquantes prises pour zéro | Garder les tests sur `null`, la validation manuelle et les compteurs |
| P1 | Historique modifié rétroactivement | Snapshots des aliments et recettes dans les `MealItem` |
| P2 | Open Food Facts | Respecter la licence ODbL (attribution), envoyer un User-Agent identifiable, cache local, saisie manuelle de secours |
| P2 | Estimations trop affirmatives | Afficher l'incertitude et la fraîcheur |

Il manque encore une CI : elle doit échouer si le format, l'analyse ou les tests échouent.

## 9. Feuille de route technique

| Ordre | Lot | Critère de sortie |
|---|---|---|
| 1 | Stabiliser le domaine | Travail en cours commité, décision poids appliquée, une seule voie de redistribution, CI verte |
| 2 | Raccorder le flux complet | Test d'intégration profil → objectif → semaine → repas → bilan → recalcul proposé |
| 3 | Couche data (Drift) | Schéma, migrations, repositories, UUID client, `updatedAt`, suppression logique ; fonctionne hors ligne |
| 4 | Synchronisation Supabase | Auth, RLS par utilisateur, file d'opérations, règles de conflit, tests de reprise de connexion |
| 5 | MVP Flutter | Profil, objectifs, journal, activité, bilan, saisie des mesures, graphiques |
| 6 | Catalogue Open Food Facts et recettes | Recherche, scan, cache, aliments personnalisés, `Recipe` distinct de `Meal` |
| 7 | Courses | Agrégation depuis les recettes, enseignes, statuts |
| 8 | Partage et industrialisation | Comptes multiples, confidentialité (export/suppression), tests E2E, déploiement Web/Android |

Validation locale : `melos bootstrap`, puis `dart format lib test`, `dart analyze` et `dart test` dans les packages purs ; `flutter analyze` et `flutter test` dans l'application.
