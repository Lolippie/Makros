import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makros_app/src/goals/goal_text.dart';
import 'package:makros_app/src/goals/goal_widgets.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import 'support.dart';

final tomorrow = today.add(const Duration(days: 1));
final birthDate = DateTime.utc(today.year - 30, 1, 1);

/// Compte déjà réglé : sèche, 64 kg, musculation trois fois par semaine.
Future<void> seedGoal(MakrosDatabase db, {bool goal = true}) async {
  await ConsentRepository(db).record(
    Consent(
      userId: user,
      kind: ConsentKind.medicalDisclaimer,
      textVersion: medicalDisclaimerVersion,
      acceptedAt: now,
    ),
  );
  final targets = TargetService(
    profiles: ProfileRepository(db),
    measurements: MeasurementRepository(db),
    weeks: WeekPlanRepository(db),
    targets: DailyTargetRepository(db),
    transitions: TransitionRepository(db),
    meals: MealRepository(db),
    consents: ConsentRepository(db),
    newId: newId,
  );
  final profile = UserProfile(
    userId: user,
    birthDate: birthDate,
    height: 168,
    gender: Gender.female,
    activityLevel: ActivityLevel.lightlyActive,
    createdAt: now,
    updatedAt: now,
  );
  await GoalService(
    targets: targets,
    planning: PlanningService(
      weeks: targets.weeks,
      targets: targets,
      newId: newId,
    ),
    newId: newId,
  ).setGoal(
    UserGoal(
      id: 'g1',
      userId: user,
      type: GoalType.cut,
      calorieAdjustmentPercentage: 15,
      startDate: today,
    ),
    profile: profile,
    weightKg: 64,
    sport: const [
      UsualSport(
        sportType: SportType.gym,
        intensity: ActivityIntensity.moderate,
        durationMinutes: 60,
        weekdays: [1, 3, 5],
      ),
    ],
    today: today,
  );
}

var _id = 0;
String newId() => 'seed-${_id++}';

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String label, String text) async {
  final finder = find.descendant(
    of: find
        .ancestor(of: find.text(label), matching: find.byType(Column))
        .first,
    matching: find.byType(TextFormField),
  );
  await tester.ensureVisible(finder.first);
  await tester.enterText(finder.first, text);
  await tester.pumpAndSettle();
}

Future<void> openMenu(WidgetTester tester, String entry) async {
  await tester.ensureVisible(find.byTooltip('Ouvrir le menu'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Ouvrir le menu'));
  await tester.pumpAndSettle();
  // Le menu ne construit que les lignes visibles.
  final menu = find.byType(Drawer);
  await tester.scrollUntilVisible(
    find.descendant(of: menu, matching: find.text(entry)),
    100,
    scrollable: find
        .descendant(of: menu, matching: find.byType(Scrollable))
        .first,
  );
  await tapText(tester, entry);
}

Future<MakrosDatabase> startProfile(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  final db = await startApp(
    tester,
    filled: false,
    size: size,
    textScale: textScale,
    seed: seedGoal,
  );
  await openMenu(tester, 'Profil et objectifs');
  return db;
}

/// Parcours complet jusqu'au résultat.
Future<void> walk(WidgetTester tester) async {
  await tapText(tester, 'Définir mon objectif');
  await tapText(tester, 'J’ai compris, continuer');
  await enter(tester, 'Date de naissance', '01011990');
  await tapText(tester, 'Femme');
  await enter(tester, 'Taille, en cm', '168');
  await enter(tester, 'Poids, en kg', '64');
  await tapText(tester, 'Continuer');
  await tapText(tester, 'Assis, avec des trajets à pied');
  await tapText(tester, 'Continuer');
  await tapText(tester, 'Ajouter un sport');
  await tapText(tester, 'Lun');
  await tapText(tester, 'Mer');
  await tapText(tester, 'Enregistrer');
  await tapText(tester, 'Continuer');
  await tapText(tester, 'Perdre du gras');
  await tapText(tester, 'Continuer');
  await tapText(tester, 'Voir mon objectif');
}

void main() {
  testWidgets('premier objectif, de l’accueil aux cibles', (tester) async {
    final db = await startApp(tester, filled: false);
    expect(find.text('kcal notées'), findsOneWidget);
    await walk(tester);
    expect(find.text('Jour par jour'), findsOneWidget);
    // Rien d'enregistré avant le dernier bouton.
    expect(await ProfileRepository(db).profile(user), isNull);

    await tapText(tester, 'Choisir cet objectif');
    expect(find.text('Objectif enregistré'), findsOneWidget);
    expect(find.text('Définir mon objectif'), findsNothing);
    final target = (await DailyTargetRepository(db).targetOn(user, today))!;
    expect(
      find.textContaining('sur ${kcalLabel(target.caloriesKcal)}'),
      findsOneWidget,
    );
    expect((await MeasurementRepository(db).weights(user)).single.weight, 64);
    final goal = (await ProfileRepository(db).activeGoal(user, today))!.value;
    expect(goal.type, GoalType.cut);
    expect(goal.calorieAdjustmentPercentage, 15);
    expect(goal.targetWeight, isNull);
  });

  testWidgets('sans objectif : refuser n’empêche rien', (tester) async {
    final db = await startApp(tester, filled: false);
    await openMenu(tester, 'Profil et objectifs');
    expect(find.text('Avant de commencer'), findsOneWidget);
    await tapText(tester, 'Rester sans objectif');
    expect(find.text('Aujourd’hui'), findsOneWidget);
    expect(find.text('Tu pourras le faire depuis le menu'), findsOneWidget);
    expect(
      await ConsentRepository(db).consent(user, ConsentKind.medicalDisclaimer),
      isNull,
    );
  });

  testWidgets('saisies impossibles et moins de 18 ans', (tester) async {
    await startApp(tester, filled: false);
    await tapText(tester, 'Définir mon objectif');
    await tapText(tester, 'J’ai compris, continuer');
    await tapText(tester, 'Continuer');
    expect(find.text('Choisis l’un des deux.'), findsOneWidget);
    expect(find.text('Écris la date comme 14/03/1998.'), findsOneWidget);

    await enter(tester, 'Date de naissance', '0101${today.year - 15}');
    await tapText(tester, 'Homme');
    expect(find.text('Enceinte ou j’allaite'), findsNothing);
    await enter(tester, 'Taille, en cm', '90');
    await enter(tester, 'Poids, en kg', '60');
    await tapText(tester, 'Continuer');
    expect(
      find.text('Ta taille doit être entre 120 et 230 cm.'),
      findsOneWidget,
    );
    await enter(tester, 'Taille, en cm', '170');
    await tapText(tester, 'Continuer');
    expect(find.text('Ton corps grandit encore'), findsOneWidget);
    await tapText(tester, 'Retour à l’accueil');
    expect(find.text('Définir mon objectif'), findsOneWidget);
  });

  testWidgets('poids visé trop bas, grossesse', (tester) async {
    await startProfile(tester);
    await tapText(tester, 'Changer d’objectif');
    await enter(tester, 'Poids visé, en kg (facultatif)', '50');
    expect(find.textContaining('moins de 53 kg'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Continuer'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();

    await tapText(tester, 'Enceinte ou j’allaite');
    await tapText(tester, 'Oui');
    await tapText(tester, 'Enregistrer');
    expect(
      find.text('Perte de poids arrêtée : objectif passé au maintien'),
      findsOneWidget,
    );
    expect(find.text('Couvrir mes besoins'), findsOneWidget);
    await tapText(tester, 'Changer d’objectif');
    await tapText(tester, 'Perdre du gras');
    expect(find.text('Poids visé, en kg (facultatif)'), findsNothing);
  });

  testWidgets('modification : recalcul proposé, gardé puis accepté', (
    tester,
  ) async {
    final db = await startProfile(tester);
    final targets = DailyTargetRepository(db);
    final before = (await targets.targetOn(user, tomorrow))!.caloriesKcal;
    await tapText(tester, 'Ta journée');
    await tapText(tester, 'Travail physique');
    await tapText(tester, 'Enregistrer');
    expect(find.text('Recalculer ton objectif ?'), findsOneWidget);
    await tester.tap(find.textContaining('Garder '));
    await tester.pumpAndSettle();
    expect(find.textContaining('cible gardée jusqu’au'), findsOneWidget);
    expect((await targets.targetOn(user, tomorrow))!.caloriesKcal, before);

    await tapText(tester, 'Poids');
    await enter(tester, 'Poids, en kg', '66,5');
    await tapText(tester, 'Enregistrer');
    await tapText(tester, 'Recalculer');
    expect(find.text('66,5 kg'), findsOneWidget);
    expect(
      (await targets.targetOn(user, tomorrow))!.caloriesKcal,
      greaterThan(before + 200),
    );
  });

  testWidgets('maintien connu', (tester) async {
    final db = await startProfile(tester);
    await tapText(tester, 'Maintien');
    await enter(tester, 'Mon maintien, en kcal par jour', '300');
    await tapText(tester, 'Enregistrer');
    expect(
      find.text('Indique une valeur entre 1 000 et 6 000 kcal.'),
      findsOneWidget,
    );
    await enter(tester, 'Mon maintien, en kcal par jour', '3500');
    expect(find.textContaining('loin de l’estimation'), findsOneWidget);
    await enter(tester, 'Mon maintien, en kcal par jour', '2300');
    await tapText(tester, 'Enregistrer');
    await tapText(tester, 'Recalculer');
    expect(find.text('Indiqué par toi'), findsOneWidget);
    final target = await DailyTargetRepository(db).targetOn(user, tomorrow);
    expect(target!.referenceCaloriesKcal, closeTo(1955, 1e-6));
  });

  testWidgets('répartition et même cible tous les jours', (tester) async {
    final db = await startProfile(tester);
    await tapText(tester, 'Répartition');
    await tester.tap(find.byTooltip('Moins de protéines'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Enregistrer');
    final goal = (await ProfileRepository(db).activeGoal(user, today))!.value;
    expect(goal.proteinGramsPerKg, 1.9);
    final target = await DailyTargetRepository(db).targetOn(user, tomorrow);
    expect(target!.target!.protein, closeTo(1.9 * 64, 1e-6));

    await tapText(tester, 'Plus les jours de sport');
    expect(find.text('La même cible tous les jours'), findsOneWidget);
    final week = await DailyTargetRepository(db)
        .targetsBetween(user, tomorrow, tomorrow.add(const Duration(days: 5)));
    expect(week.map((t) => t.caloriesKcal.round()).toSet(), hasLength(1));
  });

  testWidgets('sport : retirer la séance', (tester) async {
    final db = await startProfile(tester);
    await tapText(tester, 'Ton sport');
    await tapText(tester, 'Musculation');
    await tapText(tester, 'Retirer ce sport');
    expect(find.text('Aucun sport pour l’instant'), findsOneWidget);
    await tapText(tester, 'Enregistrer');
    await tapText(tester, 'Recalculer');
    expect(find.text('Aucun'), findsOneWidget);
    final target = await DailyTargetRepository(db).targetOn(user, tomorrow);
    expect(target!.exerciseCaloriesKcal, 0);
  });

  testWidgets('changer d’objectif par paliers', (tester) async {
    final db = await startProfile(tester);
    final before = (await DailyTargetRepository(
      db,
    ).targetOn(user, tomorrow))!.referenceCaloriesKcal;
    await tapText(tester, 'Changer d’objectif');
    await tapText(tester, 'Garder mon poids');
    await tapText(tester, 'Continuer');
    await tapText(tester, 'Choisir cet objectif');
    expect(find.text('Par paliers, conseillé'), findsOneWidget);
    await tapText(tester, 'Valider');
    expect(find.textContaining('Premier palier demain'), findsOneWidget);
    expect(find.textContaining('Par paliers, jusqu’à'), findsOneWidget);
    final after = await DailyTargetRepository(db).targetOn(user, tomorrow);
    expect(after!.referenceCaloriesKcal, closeTo(before + 100, 1e-6));
  });

  testWidgets('arrêter : plus de cible demain', (tester) async {
    final db = await startProfile(tester);
    await tapText(tester, 'Arrêter mon objectif');
    await tapText(tester, 'Arrêter');
    expect(find.text('Objectif arrêté'), findsOneWidget);
    expect(find.text('Aujourd’hui'), findsOneWidget);
    expect(await DailyTargetRepository(db).targetOn(user, tomorrow), isNull);
  });

  testWidgets('petit écran et gros texte : rien ne déborde', (tester) async {
    await startApp(
      tester,
      filled: false,
      size: const Size(320, 640),
      textScale: 2,
    );
    await walk(tester);
    await tapText(tester, 'D’où viennent ces calculs ?');
    await tapText(tester, 'Fermer');
    await tapText(tester, 'Choisir cet objectif');
    await openMenu(tester, 'Profil et objectifs');
    for (final row in ['Répartition', 'Poids', 'Maintien', 'Ta journée']) {
      await tapText(tester, row);
      await tapText(tester, 'Annuler');
    }
    await tapText(tester, 'Relire l’avertissement');
    await tapText(tester, 'Fermer');
  });

  test('dates et durées', () {
    expect(parseShortDate('29/02/2023'), isNull);
    expect(parseShortDate('29/02/2024'), DateTime.utc(2024, 2, 29));
    expect(parseShortDate('1/2/1990'), isNull);
    expect(durationLabel(45), '45 min');
    expect(durationLabel(65), '1 h 05');
    expect(durationLabel(120), '2 h');
    expect(StepsBar.count, 5);
  });
}
