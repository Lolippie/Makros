import 'dart:convert';

import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

/// Faux fournisseur : renvoie les réponses prévues, garde les prompts.
class FakeAiClient implements MealAiClient {
  FakeAiClient(this.responses);

  final List<String> responses;
  final prompts = <String>[];

  @override
  String get label => 'fake';

  @override
  AiProvider get provider => AiProvider.gemini;

  @override
  Future<String> complete({
    required String system,
    required String user,
    required Map<String, Object?> schema,
  }) async {
    prompts.add(user);
    return responses.removeAt(0);
  }
}

void main() {
  final day = DateTime.utc(2026, 12, 22);
  final now = DateTime.utc(2026, 12, 22, 8);
  const chicken = Food(
    id: 'chicken',
    name: 'Blanc de poulet',
    macros: Macros(calories: 165, protein: 31, carbohydrates: 0, fat: 3.6),
  );
  const rice = Food(
    id: 'rice',
    name: 'Riz basmati cuit',
    macros: Macros(calories: 130, protein: 2.7, carbohydrates: 28, fat: 0.3),
  );

  late MakrosDatabase db;
  late MealGenerationService service;
  late InMemoryAiConsentStore aiConsents;
  var counter = 0;

  Future<void> target(DateTime date, double calories) =>
      DailyTargetRepository(db).saveSnapshots([
        DailyTargetSnapshot(
          userId: 'u1',
          date: date,
          target: Macros(
            calories: calories,
            protein: calories * 0.075,
            carbohydrates: calories * 0.1,
            fat: calories * 0.03,
          ),
          feasibility: TargetFeasibility.valid,
          caloriesKcal: calories,
          referenceCaloriesKcal: calories,
          exerciseCaloriesKcal: 0,
          calculationVersion: 'test',
          computedAt: now,
        ),
      ], today: date);

  Map<String, Object?> meal(String type, {String name = 'Poulet riz'}) => {
    'date': '2026-12-22',
    'mealType': type,
    'name': name,
    'servings': 1,
    'prepMinutes': 20,
    'ingredients': [
      {
        'name': 'Blanc de poulet',
        'pantryFoodId': 'chicken',
        'role': 'protein',
        'approxQuantity': 150,
        'unit': 'g',
        'adjustable': true,
      },
      {
        'name': 'Riz basmati',
        'pantryFoodId': null,
        'role': 'carb',
        'approxQuantity': 150,
        'unit': 'g',
        'adjustable': true,
      },
    ],
    'steps': ['Cuire.'],
  };

  String response(List<Object?> meals) =>
      jsonEncode({'meals': meals, 'shoppingList': [], 'notes': []});

  setUp(() async {
    db = MakrosDatabase(NativeDatabase.memory());
    aiConsents = InMemoryAiConsentStore();
    await aiConsents.save(AiProvider.gemini, aiDataNoticeVersion, now);
    service = MealGenerationService(
      preferences: PreferencesRepository(db),
      pantry: PantryRepository(db),
      targets: DailyTargetRepository(db),
      meals: MealRepository(db),
      plans: PlannedMealRepository(db),
      recipes: RecipeRepository(db),
      foods: FoodRepository(db),
      aiConsents: aiConsents,
      newId: () => 'id-${counter++}',
      clock: () => now,
    );
    await FoodRepository(db).saveFood(rice, userId: 'u1');
    await PantryRepository(db).setItem(
      PantryItem.fromFood(
        userId: 'u1',
        food: chicken,
        availableQuantity: 300,
        now: now,
      ),
    );
  });
  tearDown(() => db.close());

  test('propose, relie, chiffre puis enregistre', () async {
    await target(day, 2000);
    final client = FakeAiClient([
      response([meal('lunch'), meal('dinner', name: 'Poulet riz curry')]),
    ]);
    final generation = await service.propose(
      userId: 'u1',
      client: client,
      requests: [
        SlotRequest(day, MealType.lunch),
        SlotRequest(day, MealType.dinner),
      ],
    );

    // Reste du jour partagé entre les deux créneaux.
    expect(client.prompts.single, contains('2026-12-22 | lunch | 1000 kcal'));
    expect(generation.drafts, hasLength(2));
    final draft = generation.drafts.first;
    expect(draft.slot.target.calories, 1000);
    expect(draft.ingredients.first.pantry?.foodId, 'chicken');
    expect(draft.ingredients.last.local.single.id, 'rice');

    final assembled = [
      for (final d in generation.drafts)
        service.assemble(
          userId: 'u1',
          draft: d,
          pantry: generation.pantry,
          choices: {1: d.ingredients.last.local.single},
        ),
    ];
    expect(assembled.first.unlinked, isEmpty);
    await service.save(assembled);
    final saved = await PlannedMealRepository(db).plansOn('u1', day);
    expect(
      saved.map((p) => p.name),
      unorderedEquals(['Poulet riz', 'Poulet riz curry']),
    );
    expect(
      saved.first.items.map((i) => i.foodId),
      containsAll(['chicken', 'rice']),
    );
  });

  test(
    'sans cible ou reste trop faible : créneau ignoré, aucun appel',
    () async {
      await target(day, 300);
      final client = FakeAiClient([]);
      final generation = await service.propose(
        userId: 'u1',
        client: client,
        requests: [
          SlotRequest(day, MealType.lunch),
          SlotRequest(day, MealType.dinner),
          SlotRequest(day.add(const Duration(days: 1)), MealType.lunch),
        ],
      );
      expect(client.prompts, isEmpty);
      expect(generation.drafts, isEmpty);
      expect(
        [for (final s in generation.skipped) s.reason],
        [
          SkipReason.tooLittleLeft,
          SkipReason.tooLittleLeft,
          SkipReason.noTarget,
        ],
      );
    },
  );

  test('réponse illisible : redemandée une fois', () async {
    await target(day, 2000);
    final client = FakeAiClient([
      'pas du json',
      response([meal('lunch')]),
    ]);
    final generation = await service.propose(
      userId: 'u1',
      client: client,
      requests: [SlotRequest(day, MealType.lunch)],
    );
    expect(client.prompts, hasLength(2));
    expect(generation.drafts.single.proposal.name, 'Poulet riz');

    await expectLater(
      service.propose(
        userId: 'u1',
        client: FakeAiClient(['x', 'y']),
        requests: [SlotRequest(day, MealType.lunch)],
      ),
      throwsA(isA<AiResponseException>()),
    );
  });

  test('régénération : même cible, plat précédent écarté', () async {
    await target(day, 2000);
    final first = await service.propose(
      userId: 'u1',
      client: FakeAiClient([
        response([meal('lunch')]),
      ]),
      requests: [SlotRequest(day, MealType.lunch)],
    );
    final client = FakeAiClient([
      response([meal('lunch', name: 'Saumon quinoa')]),
    ]);
    final again = await service.regenerate(
      userId: 'u1',
      client: client,
      draft: first.drafts.single,
    );
    expect(
      client.prompts.single,
      contains('Plats à ne pas reproposer : Poulet riz'),
    );
    expect(again!.proposal.name, 'Saumon quinoa');
    expect(again.slot.target, first.drafts.single.slot.target);
  });

  test('IA : aucun appel sans accord sur l\'envoi des données', () async {
    await target(day, 2000);
    final client = FakeAiClient([
      response([meal('lunch')]),
    ]);
    final refused = MealGenerationService(
      preferences: PreferencesRepository(db),
      pantry: PantryRepository(db),
      targets: DailyTargetRepository(db),
      meals: MealRepository(db),
      plans: PlannedMealRepository(db),
      recipes: RecipeRepository(db),
      foods: FoodRepository(db),
      aiConsents: InMemoryAiConsentStore(),
      newId: () => 'id-${counter++}',
      clock: () => now,
    );
    await expectLater(
      refused.propose(
        userId: 'u1',
        client: client,
        requests: [SlotRequest(day, MealType.lunch)],
      ),
      throwsA(isA<AiConsentRequiredException>()),
    );
    expect(client.prompts, isEmpty);
  });
}
