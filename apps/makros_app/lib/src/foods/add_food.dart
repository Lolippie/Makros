import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../theme.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'food_editor.dart';
import 'name_search_screen.dart';
import 'scan_screen.dart';

/// Aliment trouvé ou créé, pas encore enregistré. [known] : il est déjà dans
/// les aliments.
typedef NewFood = ({Food food, FoodSource source, bool known});

enum _Way { scan, name, manual }

/// Scan, recherche par nom ou saisie, puis enregistrement. Rend l'aliment, ou
/// null si rien n'est choisi.
Future<Food?> addFood(
  BuildContext context,
  WidgetRef ref, {
  String name = '',
  bool aboveButton = false,
}) async {
  final way = await openSheet<_Way>(context, const _WaySheet());
  if (way == null || !context.mounted) return null;
  final found = await switch (way) {
    _Way.scan => _push(context, const ScanScreen()),
    _Way.name => _push(context, NameSearchScreen(initialName: name)),
    _Way.manual => openFoodEditor(context, name: name).then(_manual),
  };
  if (found == null || !context.mounted) return null;
  return keepFood(context, ref, found, aboveButton: aboveButton);
}

/// Scanne un produit et l'enregistre.
Future<Food?> scanFood(BuildContext context, WidgetRef ref) async {
  final found = await _push(context, const ScanScreen());
  if (found == null || !context.mounted) return null;
  return keepFood(context, ref, found);
}

/// Null si l'enregistrement a échoué (l'erreur est alors affichée).
Future<Food?> keepFood(
  BuildContext context,
  WidgetRef ref,
  NewFood found, {
  bool aboveButton = false,
}) async {
  final food = found.food;
  if (found.known) return food;
  final repository = ref.read(foodRepositoryProvider);
  final userId = ref.read(userIdProvider);
  var saved = false;
  await runWithUndo(context, '${food.name} est dans tes aliments', () async {
    await repository.saveFood(
      food,
      // Une fiche Open Food Facts est un cache du téléphone, sans
      // propriétaire ni synchronisation.
      userId: found.source == FoodSource.manual ? userId : null,
      source: found.source,
    );
    saved = true;
    return () => repository.deleteFood(food.id);
  }, aboveButton: aboveButton);
  return saved ? food : null;
}

NewFood? _manual(Food? food) =>
    food == null ? null : (food: food, source: FoodSource.manual, known: false);

Future<NewFood?> _push(BuildContext context, Widget screen) =>
    Navigator.push<NewFood>(context, MaterialPageRoute(builder: (_) => screen));

class _WaySheet extends StatelessWidget {
  const _WaySheet();

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: 'Ajouter un aliment',
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _choice(
            context,
            _Way.scan,
            CardTone.lavande,
            Icons.qr_code_scanner_rounded,
            'Scanner un produit',
            'Tout ce qui a un code-barres',
          ),
          _choice(
            context,
            _Way.name,
            CardTone.sauge,
            Icons.search_rounded,
            'Chercher par nom',
            'Fruits, légumes, ou un produit sans son emballage',
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, _Way.manual),
            child: const Text('Créer à la main'),
          ),
        ],
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Retour'),
      ),
    ],
  );

  Widget _choice(
    BuildContext context,
    _Way way,
    CardTone tone,
    IconData icon,
    String title,
    String detail,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      button: true,
      child: ToneCard(
        tone: tone,
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => Navigator.pop(context, way),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
              child: Row(
                children: [
                  Icon(icon, size: 32),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: display(20)),
                        const SizedBox(height: 2),
                        Text(detail),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
