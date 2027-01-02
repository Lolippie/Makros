import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_core/makros_core.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart' hide dayLabel;

import '../text.dart';
import 'app_storage.dart';

/// Fourni au démarrage (voir main.dart).
final storageProvider = Provider<AppStorage>(
  (ref) => throw UnimplementedError('storageProvider non fourni'),
);

final databaseProvider = Provider((ref) => ref.watch(storageProvider).database);

/// Propriétaire des données : change à la connexion et à la déconnexion.
class OwnerNotifier extends Notifier<Owner> {
  @override
  Owner build() => ref.watch(storageProvider).owner;

  Future<void> save(Owner owner) async {
    await ref.read(storageProvider).saveOwner(owner);
    state = owner;
  }
}

final ownerProvider = NotifierProvider<OwnerNotifier, Owner>(OwnerNotifier.new);

final userIdProvider = Provider(
  (ref) => ref.watch(ownerProvider.select((owner) => owner.id)),
);

final mealRepositoryProvider = Provider(
  (ref) => MealRepository(ref.watch(databaseProvider)),
);
final foodRepositoryProvider = Provider(
  (ref) => FoodRepository(ref.watch(databaseProvider)),
);
final favoriteRepositoryProvider = Provider(
  (ref) => FavoriteRepository(ref.watch(databaseProvider)),
);
final recipeRepositoryProvider = Provider(
  (ref) => RecipeRepository(ref.watch(databaseProvider)),
);
final journalServiceProvider = Provider(
  (ref) =>
      JournalService(meals: ref.watch(mealRepositoryProvider), newId: newUuid),
);

final plannedMealRepositoryProvider = Provider(
  (ref) => PlannedMealRepository(ref.watch(databaseProvider)),
);
final pantryRepositoryProvider = Provider(
  (ref) => PantryRepository(ref.watch(databaseProvider)),
);
final shoppingRepositoryProvider = Provider(
  (ref) => ShoppingRepository(ref.watch(databaseProvider)),
);
final shoppingServiceProvider = Provider(
  (ref) => ShoppingService(
    shopping: ref.watch(shoppingRepositoryProvider),
    plans: ref.watch(plannedMealRepositoryProvider),
    recipes: ref.watch(recipeRepositoryProvider),
    pantry: ref.watch(pantryRepositoryProvider),
    newId: newUuid,
  ),
);
final shoppingAlternativesProvider = Provider(
  (ref) => ShoppingAlternativesService(
    shopping: ref.watch(shoppingRepositoryProvider),
    plans: ref.watch(plannedMealRepositoryProvider),
    recipes: ref.watch(recipeRepositoryProvider),
    foods: ref.watch(foodRepositoryProvider),
    favorites: ref.watch(favoriteRepositoryProvider),
    pantry: ref.watch(pantryRepositoryProvider),
    meals: ref.watch(mealRepositoryProvider),
    newId: newUuid,
  ),
);

final foodEditServiceProvider = Provider(
  (ref) => FoodEditService(
    foods: ref.watch(foodRepositoryProvider),
    favorites: ref.watch(favoriteRepositoryProvider),
    recipes: ref.watch(recipeRepositoryProvider),
    plans: ref.watch(plannedMealRepositoryProvider),
    pantry: ref.watch(pantryRepositoryProvider),
  ),
);

final targetServiceProvider = Provider((ref) {
  final db = ref.watch(databaseProvider);
  return TargetService(
    profiles: ProfileRepository(db),
    measurements: MeasurementRepository(db),
    weeks: WeekPlanRepository(db),
    targets: DailyTargetRepository(db),
    transitions: TransitionRepository(db),
    meals: ref.watch(mealRepositoryProvider),
    consents: ConsentRepository(db),
    newId: newUuid,
  );
});
final goalServiceProvider = Provider((ref) {
  final targets = ref.watch(targetServiceProvider);
  return GoalService(
    targets: targets,
    planning: PlanningService(
      weeks: targets.weeks,
      targets: targets,
      newId: newUuid,
    ),
    newId: newUuid,
  );
});

/// Change à chaque écriture en base : les lectures ci-dessous se refont.
final revisionProvider = StreamProvider<int>((ref) {
  var revision = 0;
  return ref.watch(databaseProvider).tableUpdates().map((_) => ++revision);
});

/// Jour civil en cours ; relu au retour dans l'app (passage de minuit).
class TodayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final listener = AppLifecycleListener(
      onResume: () => state = civilDay(DateTime.now()),
    );
    ref.onDispose(listener.dispose);
    return civilDay(DateTime.now());
  }
}

final todayProvider = NotifierProvider<TodayNotifier, DateTime>(
  TodayNotifier.new,
);

/// Jour choisi dans « Mes repas » ; null pour suivre aujourd'hui.
class PickedDayNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void show(DateTime day) =>
      state = day == ref.read(todayProvider) ? null : day;
}

final pickedDayProvider = NotifierProvider<PickedDayNotifier, DateTime?>(
  PickedDayNotifier.new,
);

/// Jour affiché dans « Mes repas ».
final shownDayProvider = Provider<DateTime>(
  (ref) => ref.watch(pickedDayProvider) ?? ref.watch(todayProvider),
);

typedef Period = ({DateTime from, DateTime to});

/// Repas mangés et prévus d'une période, lus ensemble : un repas qui passe
/// de prévu à mangé ne disparaît pas entre deux lectures.
typedef LoggedMeals = ({List<Meal> meals, List<PlannedMeal> plans});

final loggedMealsProvider = FutureProvider.family<LoggedMeals, Period>((
  ref,
  period,
) async {
  ref.watch(revisionProvider);
  final userId = ref.watch(userIdProvider);
  final journal = ref.watch(mealRepositoryProvider);
  final plans = ref.watch(plannedMealRepositoryProvider);
  return (
    meals: await journal.mealsBetween(userId, period.from, period.to),
    plans: await plans.plansBetween(userId, period.from, period.to),
  );
});

/// Aliments mangés récemment, du plus fréquent au moins fréquent, avec leur
/// dernière quantité.
final recentFoodsProvider = FutureProvider<List<RecentFood>>((ref) async {
  ref.watch(revisionProvider);
  final today = ref.watch(todayProvider);
  final meals = await ref
      .watch(mealRepositoryProvider)
      .mealsBetween(
        ref.watch(userIdProvider),
        today.subtract(const Duration(days: QuickAddService.recentDays - 1)),
        today,
      );
  return recentFoods(meals, limit: 50);
});

/// Cible d'un jour ; null tant qu'aucune n'est calculée.
final targetProvider = FutureProvider.family<DailyTargetSnapshot?, DateTime>((
  ref,
  day,
) {
  ref.watch(revisionProvider);
  return DailyTargetRepository(ref.watch(databaseProvider))
      .targetOn(ref.watch(userIdProvider), day);
});

/// Objectif en cours ; null si aucun.
final goalProvider = FutureProvider<UserGoal?>((ref) {
  ref.watch(revisionProvider);
  return ref
      .watch(goalServiceProvider)
      .current(ref.watch(userIdProvider), ref.watch(todayProvider));
});

/// Dernière pesée (kg) ; null si aucune.
final weightProvider = FutureProvider<double?>((ref) async {
  ref.watch(revisionProvider);
  final weights = await MeasurementRepository(ref.watch(databaseProvider))
      .weights(ref.watch(userIdProvider));
  if (weights.isEmpty) return null;
  return weights
      .reduce((a, b) => b.measuredAt.isAfter(a.measuredAt) ? b : a)
      .weight;
});

final recipesProvider = FutureProvider<List<Recipe>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(recipeRepositoryProvider).recipes(ref.watch(userIdProvider));
});

/// Aliments utilisables et favoris.
class FoodCatalog {
  const FoodCatalog({required this.all, required this.favorites});

  final List<Food> all;

  /// Par identifiant d'aliment.
  final Map<String, FavoriteFood> favorites;

  List<Food> get favoriteFoods => [
    for (final f in all)
      if (favorites.containsKey(f.id)) f,
  ];
}

final foodCatalogProvider = FutureProvider<FoodCatalog>((ref) async {
  ref.watch(revisionProvider);
  final userId = ref.watch(userIdProvider);
  final foods = await ref.watch(foodRepositoryProvider).foods(userId);
  final favorites = await ref.watch(favoriteRepositoryProvider).foods(userId);
  final known = {for (final f in foods) f.id};
  return FoodCatalog(
    // Un favori venu d'un autre appareil n'a que sa copie.
    all: [
      ...foods,
      for (final f in favorites)
        if (!known.contains(f.foodId)) f.toFood(),
    ]..sort((a, b) => searchKey(a.name).compareTo(searchKey(b.name))),
    favorites: {for (final f in favorites) f.foodId: f},
  );
});

/// Repas prévus des sept jours qui commencent à la date donnée.
final plansProvider = FutureProvider.family<List<PlannedMeal>, DateTime>((
  ref,
  from,
) {
  ref.watch(revisionProvider);
  return ref
      .watch(plannedMealRepositoryProvider)
      .plansBetween(
        ref.watch(userIdProvider),
        from,
        from.add(const Duration(days: 6)),
      );
});

final pantryProvider = FutureProvider<List<PantryItem>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(pantryRepositoryProvider).items(ref.watch(userIdProvider));
});

/// Liste de courses en cours (la plus récente) et repas prévus de sa période.
typedef CurrentShopping = ({ShoppingList? list, List<PlannedMeal> plans});

final shoppingProvider = FutureProvider<CurrentShopping>((ref) async {
  ref.watch(revisionProvider);
  final userId = ref.watch(userIdProvider);
  final plans = ref.watch(plannedMealRepositoryProvider);
  final lists = await ref.watch(shoppingRepositoryProvider).lists(userId);
  final list = lists.firstOrNull;
  final from = list?.fromDate;
  return (
    list: list,
    plans: from == null
        ? const <PlannedMeal>[]
        : await plans.plansBetween(userId, from, list!.toDate!),
  );
});
