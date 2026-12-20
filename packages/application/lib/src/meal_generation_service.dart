import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import 'consent_service.dart';

/// Créneau demandé par l'utilisateur.
class SlotRequest {
  SlotRequest(DateTime date, this.type) : date = civilDay(date);

  final DateTime date;
  final MealType type;
}

enum SkipReason {
  /// Pas de cible ce jour-là, ou jour invalide (règle A2).
  noTarget,

  /// Reste du jour trop faible pour un repas.
  tooLittleLeft,
}

class SkippedSlot {
  const SkippedSlot(this.request, this.reason);

  final SlotRequest request;
  final SkipReason reason;
}

/// Aliments possibles pour un ingrédient proposé par l'IA.
class IngredientCandidates {
  const IngredientCandidates({
    required this.ingredient,
    required this.pantry,
    required this.local,
  });

  final AiIngredient ingredient;

  /// Article du garde-manger cité par l'IA (vérifié), relié d'office.
  final PantryItem? pantry;

  /// Aliments personnels ou en cache dont le nom correspond : à confirmer
  /// par l'utilisateur. Open Food Facts : [MealGenerationService.searchOnline].
  final List<Food> local;
}

/// Repas proposé, avant confirmation des aliments.
class MealDraft {
  const MealDraft({
    required this.slot,
    required this.proposal,
    required this.ingredients,
  });

  /// Créneau et sa cible (gardée pour une régénération).
  final MealSlot slot;
  final AiMealProposal proposal;
  final List<IngredientCandidates> ingredients;
}

class MealGeneration {
  const MealGeneration({
    required this.drafts,
    required this.skipped,
    required this.rejected,
    required this.missingSlots,
    required this.shoppingList,
    required this.notes,
    required this.pantry,
  });

  final List<MealDraft> drafts;
  final List<SkippedSlot> skipped;
  final List<AiRejection> rejected;
  final List<String> missingSlots;
  final List<AiShoppingEntry> shoppingList;
  final List<String> notes;

  /// Garde-manger au moment de la génération, pour [MealGenerationService.assemble].
  final List<PantryItem> pantry;
}

/// Génération de repas par l'IA (« apporte ta propre clé »).
///
/// 1. [propose] : cibles des créneaux, prompt, appel, validation, aliments
///    candidats. Rien n'est enregistré.
/// 2. L'utilisateur confirme un aliment par ingrédient ([searchOnline] pour
///    chercher sur Open Food Facts).
/// 3. [assemble] : quantités et macros calculées par le solveur.
/// 4. [save] : repas prévus enregistrés.
///
/// Les erreurs du fournisseur ([AiProviderException]) remontent telles
/// quelles ; une réponse illisible est redemandée une fois, puis
/// [AiResponseException].
class MealGenerationService {
  MealGenerationService({
    required this.preferences,
    required this.pantry,
    required this.targets,
    required this.meals,
    required this.plans,
    required this.recipes,
    required this.foods,
    this.openFoodFacts,
    required this.aiConsents,
    required this.newId,
    this.clock = systemClock,
  });

  final PreferencesRepository preferences;
  final PantryRepository pantry;
  final DailyTargetRepository targets;
  final MealRepository meals;
  final PlannedMealRepository plans;
  final RecipeRepository recipes;
  final FoodRepository foods;
  final OpenFoodFactsService? openFoodFacts;

  /// Accords sur l'envoi des données, par fournisseur : exigés avant tout
  /// appel ([AiConsentRequiredException]).
  final AiConsentStore aiConsents;
  final String Function() newId;
  final Clock clock;

  /// En dessous, le créneau est ignoré plutôt que de proposer un en-cas
  /// déguisé en repas.
  static const minSlotCalories = 200.0;

  /// Candidats locaux proposés par ingrédient.
  static const candidateLimit = 5;

  Future<MealGeneration> propose({
    required String userId,
    required MealAiClient client,
    required List<SlotRequest> requests,
    String? freeText,
    List<String> avoidDishes = const [],
  }) async {
    final (slots, skipped) = await _slots(userId, requests);
    return _generate(
      userId: userId,
      client: client,
      slots: slots,
      skipped: skipped,
      freeText: freeText,
      avoidDishes: avoidDishes,
    );
  }

  /// Nouveau plat pour le créneau de [draft], avec la même cible, sans
  /// reproposer les plats déjà vus. Null si l'IA n'a rien proposé de valide.
  Future<MealDraft?> regenerate({
    required String userId,
    required MealAiClient client,
    required MealDraft draft,
    String? freeText,
    List<String> alsoAvoid = const [],
  }) async {
    final generation = await _generate(
      userId: userId,
      client: client,
      slots: [draft.slot],
      skipped: const [],
      freeText: freeText,
      avoidDishes: [draft.proposal.name, ...alsoAvoid],
    );
    return generation.drafts.isEmpty ? null : generation.drafts.single;
  }

  /// Recherche Open Food Facts d'un ingrédient (à la demande : l'API limite
  /// le nombre de recherches par minute).
  Future<FoodSearchResult> searchOnline(String userId, String name) async {
    final off = openFoodFacts;
    if (off == null) {
      return FoodSearchResult(
        local: await foods.search(userId, name),
        online: const [],
      );
    }
    return (await off.search(userId, name)).result;
  }

  /// Chiffre [draft] avec les aliments confirmés ([choices] : index de
  /// l'ingrédient → aliment). Les ingrédients du garde-manger sont reliés
  /// d'office.
  AssembledMeal assemble({
    required String userId,
    required MealDraft draft,
    required List<PantryItem> pantry,
    Map<int, Food> choices = const {},
  }) => assembleMeal(
    userId: userId,
    proposal: draft.proposal,
    target: draft.slot.target,
    pantry: pantry,
    choices: choices,
    newId: newId,
    now: clock(),
  );

  /// Enregistre les repas prévus (ceux sans aucun ingrédient relié sont
  /// ignorés). Renvoie les plans enregistrés.
  Future<List<PlannedMeal>> save(List<AssembledMeal> meals) async {
    final saved = <PlannedMeal>[];
    for (final meal in meals) {
      final plan = meal.plan;
      if (plan == null) continue;
      await plans.savePlan(plan);
      saved.add(plan);
    }
    return saved;
  }

  /// Cible de chaque créneau : reste du jour (cible figée − journal −
  /// repas prévus non mangés), partagé à parts égales entre les créneaux
  /// demandés ce jour-là.
  Future<(List<MealSlot>, List<SkippedSlot>)> _slots(
    String userId,
    List<SlotRequest> requests,
  ) async {
    final byDay = <DateTime, List<SlotRequest>>{};
    final seen = <String>{};
    for (final r in requests) {
      if (seen.add(slotKey(r.date, r.type))) {
        (byDay[r.date] ??= []).add(r);
      }
    }
    final allRecipes = {for (final r in await recipes.recipes(userId)) r.id: r};
    final slots = <MealSlot>[];
    final skipped = <SkippedSlot>[];
    for (final MapEntry(key: day, value: dayRequests) in byDay.entries) {
      final remaining = remainingForDay(
        target: await targets.targetOn(userId, day),
        eaten: await meals.mealsOn(userId, day),
        plans: await plans.plansOn(userId, day),
        recipes: allRecipes,
        share: 1 / dayRequests.length,
      );
      for (final r in dayRequests) {
        if (remaining == null) {
          skipped.add(SkippedSlot(r, SkipReason.noTarget));
        } else if (remaining.macros.calories < minSlotCalories) {
          skipped.add(SkippedSlot(r, SkipReason.tooLittleLeft));
        } else {
          slots.add(
            MealSlot(date: r.date, type: r.type, target: remaining.macros),
          );
        }
      }
    }
    return (slots, skipped);
  }

  Future<MealGeneration> _generate({
    required String userId,
    required MealAiClient client,
    required List<MealSlot> slots,
    required List<SkippedSlot> skipped,
    String? freeText,
    required List<String> avoidDishes,
  }) async {
    final stock = await pantry.items(userId);
    if (slots.isEmpty) {
      return MealGeneration(
        drafts: const [],
        skipped: skipped,
        rejected: const [],
        missingSlots: const [],
        shoppingList: const [],
        notes: const [],
        pantry: stock,
      );
    }
    final consent = await aiConsents.consent(client.provider);
    if (consent == null || consent.version < aiDataNoticeVersion) {
      throw AiConsentRequiredException(client.provider);
    }
    final prefs = await preferences.load(userId);
    final prompt = buildMealPrompt(
      slots: slots,
      pantry: stock,
      preferences: prefs,
      freeText: freeText,
      avoidDishes: avoidDishes,
    );

    Future<AiMealPlan> attempt() async => parseMealPlan(
      await client.complete(
        system: prompt.system,
        user: prompt.user,
        schema: prompt.schema,
      ),
      slots: slots,
      pantry: stock,
      preferences: prefs,
    );

    AiMealPlan plan;
    try {
      plan = await attempt();
    } on AiResponseException {
      plan = await attempt();
    }

    final bySlot = {for (final s in slots) s.key: s};
    final byFood = {for (final p in stock) p.foodId: p};
    return MealGeneration(
      drafts: [
        for (final meal in plan.meals)
          MealDraft(
            slot: bySlot[meal.slot]!,
            proposal: meal,
            ingredients: [
              for (final ing in meal.ingredients)
                IngredientCandidates(
                  ingredient: ing,
                  pantry: byFood[ing.pantryFoodId],
                  local: ing.pantryFoodId != null
                      ? const []
                      : await foods.search(
                          userId,
                          ing.name,
                          limit: candidateLimit,
                        ),
                ),
            ],
          ),
      ],
      skipped: skipped,
      rejected: plan.rejected,
      missingSlots: plan.missingSlots,
      shoppingList: plan.shoppingList,
      notes: plan.notes,
      pantry: stock,
    );
  }
}
