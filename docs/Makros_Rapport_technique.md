# Makros — Rapport technique et état d'avancement

**Version documentaire : 30 décembre 2026**
**Périmètre :** application Flutter Web et Android, logique métier, modèles, données, synchronisation, tests.
**Référence :** le dépôt Git (branche `main`). Le détail de chaque lot et les décisions sont dans `AUDIT.md` (sections indiquées par §).

## 1. Synthèse

Makros est une application de suivi nutritionnel et sportif, à usage personnel et gratuit, alimentée par Open Food Facts. Elle a vocation à être partagée ensuite avec d'autres personnes. Le moteur métier est indépendant de l'interface et de la persistance.

**État vérifié le 30 décembre 2026 :** le back est fonctionnel et testé ; aucun écran n'existe encore.

| Couche | Package | État | Tests |
|---|---|---|---:|
| Transverse | `makros_core` (`packages/core`) | Jour civil commun | 2 |
| Modèles | `makros_models` (`packages/models`) | ~2 200 lignes | 23 |
| Moteur métier | `makros_nutrition` (`packages/domain`) | ~8 500 lignes | 508 |
| Données | `makros_data` (`packages/data`) | ~5 700 lignes hors code généré : Drift v16, synchronisation Supabase, Open Food Facts, clients IA, lecture FIT | 152 |
| Cas d'usage | `makros_application` (`packages/application`) | ~2 100 lignes : services appelés par les écrans | 52 |
| Application | `makros_app` (`apps/makros_app`) | Gabarit Flutter par défaut (compteur) | 1 |

`dart analyze --fatal-infos` et le format sont sans erreur sur tous les packages. Un test supplémentaire vérifie la synchronisation contre un vrai Supabase local ; il est ignoré sans configuration (`docs/SUPABASE.md`).

### Fonctionnalités prêtes côté back

| Domaine | Contenu | § |
|---|---|---|
| Profil et corps | Profil, objectifs, poids, masse grasse, masse musculaire, mensurations | 20 |
| Cibles | Calcul, figeage par jour, recalcul proposé, dépense mesurée, transitions, diet break | 11, 23, 24, 26, 28 |
| Planning | Semaines, séances prévues, copie d'une semaine, projection du poids | 22 |
| Repas | Journal, repas prévus, recettes, garde-manger, solveur de quantités, favoris et saisie rapide | 13 à 15, 18 |
| Aliments | Open Food Facts : recherche, code-barres, cache local | 10 |
| IA | Semaine de repas avec la clé de l'utilisateur (Gemini ou OpenRouter) | 16 |
| Courses | Liste depuis les repas prévus, rangement, alternatives | 17, 25 |
| Musculation | Saisie série par série, repères, courbe, chrono de repos, stagnation, renommage et fusion d'exercices, import Garmin (`.fit`) | 27, 34 à 36 |
| Tableau de bord | Moyennes sur 7, 30 et 90 jours, repères secondaires | 21, 31 |
| Compte et RGPD | Synchronisation, accords datés, export, suppression du compte | 12, 29, 30 |

### Décisions structurantes

| Sujet | Décision |
|---|---|
| Persistance | Local d'abord avec synchronisation : **Drift (SQLite) + Supabase** ; le compte est facultatif |
| Ordre des travaux | Back d'abord, écrans ensuite (3 décembre 2026) |
| Bornes masse grasse | **3–60 %** |
| Tolérance poids 1 kg | **Affichage seulement** (état `near`) ; le marqueur historique exige d'atteindre ou de dépasser la cible |
| Meal / Recipe | **Deux types distincts** : Meal = repas consommé (occurrence datée) ; Recipe = plat réutilisable, ajoutable à un Meal |
| Musculation | Des repères (dernière séance, plus lourd récent, courbe), **aucun objectif de séance** ; réglages modifiables par l'utilisateur |
| Garmin | Import de fichier pour tous ; connexion automatique réservée à la version personnelle |
| Identité visuelle | Charte B4 « Bandes », déjà appliquée aux e-mails |

## 2. Architecture et environnement

Monorepo Dart/Flutter, workspace pub (`pubspec.yaml` racine) et scripts Melos.

```text
apps/makros_app/      # makros_app         — interface Flutter Web / Android (à faire)
packages/
  core/               # makros_core        — utilitaires transversaux
  models/             # makros_models      — entités, enums, validation métier
  domain/             # makros_nutrition   — services purs, sans I/O
    lib/nutrition/    #   énergie, macros, transition, planning, bilans, quantités
    lib/progress/     #   poids, masse grasse, objectifs, dépense mesurée
    lib/strength/     #   repères, courbes, stagnation, chrono de repos
    lib/shopping/, lib/favorites/, lib/dashboard/, lib/ai/
  data/               # makros_data        — accès aux données
    lib/src/database/ #   schéma Drift et migrations
    lib/src/repositories/, sync/, open_food_facts/, ai/, fit/, privacy/
  application/        # makros_application — cas d'usage appelés par les écrans
supabase/             # migrations SQL, tests RLS, modèles d'e-mails
```

Attention : le dossier `packages/domain` contient le package nommé `makros_nutrition`. Les imports utilisent le nom du package (`package:makros_nutrition/...`).

Principes : dépendances orientées vers les modèles, aucune persistance ni I/O dans le domaine, configuration explicite, résultats typés, pas d'heure système implicite ni d'état global.

Scripts Melos : `run:web`, `run:android`, `build:web`, `build:android`, `analyze`, `test:dart`, `test:flutter`, `test`.

## 3. Modèles et synchronisation

| Domaine | Modèles principaux |
|---|---|
| Utilisateur | `UserProfile`, `UserGoal`, `WeightHistory`, `BodyFatHistory`, `MuscleMassHistory`, `BodyMeasurement`, `MealPreferences`, `Consent` |
| Alimentation | `Food`, `Macros`, `SecondaryNutrients`, `Meal`, `MealItem`, `PlannedMeal`, `PantryItem`, `DailyTargetSnapshot`, `NutritionTransition` |
| Recettes et favoris | `Recipe`, `RecipeStep`, `FavoriteFood`, `FavoriteRecipe` |
| Sport | `WeekPlan`, `PlannedActiveDay`, `PlannedSession`, `Workout`, `WorkoutSet`, `ExerciseSettings` |
| Courses | `ShoppingList`, `ShoppingItem` |

La base locale (Drift, schéma v16) et Supabase ont les mêmes **30 tables**. Côté serveur, 19 migrations, appliquées au projet en ligne.

Règles de synchronisation (`SyncEngine`) :

- identifiants créés par l'app, `updated_at`, `version` et suppression logique (`deleted_at`) sur chaque ligne ;
- réception puis envoi ; la dernière écriture gagne ;
- un marqueur « objectif atteint » ne revient jamais à faux ;
- une même semaine ou un même jour planifié sur deux appareils : la version du serveur est gardée ;
- rien n'est envoyé sans accord sur la politique de confidentialité ;
- RLS par utilisateur sur toutes les tables, vérifiée en CI.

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
- La répartition selon l'activité passe uniquement par `NutritionTargetDistributionService`. L'ancien `NutritionActivityRedistributionService` a été supprimé.

Décision A2 (conservée) : une journée déjà insuffisante reste visible en `invalid`, avec des macros `null` et les causes du calculateur. Elle ne doit pas perdre davantage de calories. Si la contrainte ne peut pas être tenue, la redistribution de la semaine est neutralisée.

## 5. Bilans nutritionnels quotidiens et hebdomadaires

Composants : `DailyNutritionService`, `DailyNutritionGoalEvaluator`, `WeeklyNutritionService`, `NutritionMacrosValidator`, `NutritionCalendar`, `DailyNutritionConfig`, `DailyNutritionValidation` (modèle).

Contrats métier (inchangés) :

- Un jour sans repas a une consommation **inconnue**, pas zéro ; écarts et verdict sont `null`.
- Une validation manuelle sans repas signifie « journée traitée », pas « objectifs atteints ». Elle compte dans la couverture, pas dans la réussite.
- L'ajout d'un repas prime sur une validation manuelle obsolète, que le repository révoque.
- Les jours futurs et le jour courant sans repas ne dégradent pas la couverture.
- Les fourchettes calories/glucides/lipides restent `pending` avant la clôture du jour, sauf dépassement. Les minimums protéines/fibres peuvent être atteints pendant la journée.
- Aucun écart ne modifie les cibles des jours suivants : le bilan est informatif.

## 6. Suivi du poids et des objectifs (`lib/progress`)

### WeightProgressService

Compare deux fenêtres consécutives de jours civils : moyennes journalières, puis moyennes de fenêtre. La variation hebdomadaire vaut `7 × différence / écart entre centres`. Le service contrôle la fraîcheur, les doublons et les bornes plausibles configurables. La variation est descriptive, pas une prédiction.

### GoalProgressService

La tolérance de 1 kg sert seulement à l'affichage :

- `near` : dans la tolérance, mais cible pas encore atteinte ; aucun marqueur ;
- `reached` : cible atteinte ou dépassée dans le sens de la phase (cut : poids ≤ cible ; bulk : poids ≥ cible) ; c'est le seul cas qui pose le marqueur historique ;
- maintenance : aucun marqueur automatique.

### UserGoal

Les objectifs de poids et de masse grasse sont indépendants. Une modification réelle d'une cible réinitialise seulement son propre historique. La normalisation de la méthode de mesure ignore la casse, les espaces et les accents. `repairHistory`, `markAchieved` (idempotent) et `close` sont en place. Les anomalies exposent `isHistorical`, `isBlocking` et leurs portées (`affectsWeight`, `affectsBodyFat`, `affectsNutritionConfig`, `affectsIdentityOrPeriod`).

### UserGoalProgressService

Il orchestre le poids et la masse grasse avec des résultats et des erreurs indépendants (`bodyFatProgress` / `bodyFatError`), et expose `shouldMarkWeightAchieved` et `shouldMarkBodyFatAchieved`. La persistance des marqueurs relève de la couche data, avec contrôle de version (voir les règles de synchronisation, partie 3).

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

La CI (GitHub Actions) bloque la fusion si le format, l'analyse, les tests, le code Drift généré, les migrations ou la RLS échouent. Elle cherche aussi les secrets.

| Priorité | Risque | Action |
|---|---|---|
| P0 | Aucun écran : rien n'est validé en usage réel | Commencer par l'écran de séance |
| P0 | Politique de confidentialité non publiée (données de santé) | La publier avant tout partage |
| P1 | Synchronisation complète vérifiée sur un Supabase local, pas sur le projet en ligne | La vérifier avec le premier écran de connexion |
| P1 | Lecture FIT essayée sur un seul vrai fichier | Essayer d'autres montres et séances |
| P1 | Réimporter une séance Garmin efface ses corrections | Prévenir l'utilisateur dans l'écran d'import |
| P2 | Brevo réécrit les liens des e-mails et ajoute un pixel | Désactivation à demander au support |
| P2 | Open Food Facts | User-Agent et cache faits ; afficher l'attribution (ODbL) dans l'app |
| P2 | Estimations trop affirmatives | Afficher l'incertitude et la fraîcheur |

## 9. Feuille de route technique

| Ordre | Lot | État |
|---|---|---|
| 1 | Domaine stabilisé | Fait |
| 2 | Flux complet profil → objectif → semaine → repas → bilan | Fait |
| 3 | Couche data (Drift) | Fait |
| 4 | Synchronisation Supabase, RLS | Fait |
| 5 | Open Food Facts, recettes, repas prévus, courses, IA | Fait côté back |
| 6 | Musculation, import Garmin | Fait côté back |
| 7 | Écrans Flutter (`docs/front/a-faire.md`) | **À faire** |
| 8 | Connexion Garmin personnelle, Health Connect, `.zip` Garmin | À faire |
| 9 | Publication : politique de confidentialité, signature, déploiement (`docs/taches-importantes/README.md`) | À faire |

Validation locale : `dart format`, puis `dart analyze --fatal-infos` et `dart test` dans chaque package ; `flutter analyze` et `flutter test` dans l'application.
