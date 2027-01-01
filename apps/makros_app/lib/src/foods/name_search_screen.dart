import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';

import '../data/providers.dart';
import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/list_box.dart';
import '../widgets/page_frame.dart';
import '../widgets/tone.dart';
import 'add_food.dart';
import 'food_editor.dart';
import 'food_sources.dart';
import 'product_lookup.dart';

/// Recherche Open Food Facts par nom et marque ; rend l'aliment choisi, sans
/// l'enregistrer.
class NameSearchScreen extends ConsumerStatefulWidget {
  const NameSearchScreen({super.key, this.initialName = ''});

  final String initialName;

  @override
  ConsumerState<NameSearchScreen> createState() => _NameSearchScreenState();
}

class _NameSearchScreenState extends ConsumerState<NameSearchScreen> {
  late final _name = TextEditingController(text: widget.initialName);
  final _brand = TextEditingController();
  var _busy = false;

  /// Attente du réseau ; finie dès que la fiche s'ouvre.
  var _loading = false;
  String? _alert;
  ({List<Food> local, List<OffSearchHit> online})? _results;

  bool get _ready => _name.text.trim().length > 1;

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (!_ready || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = _loading = true;
      _alert = null;
    });
    final name = _name.text;
    final brand = _brand.text.trim();
    final out = await ref
        .read(openFoodFactsProvider)
        .search(
          ref.read(userIdProvider),
          name,
          brand: brand.isEmpty ? null : brand,
        );
    if (!mounted) return;
    final error = out.onlineError;
    setState(() {
      _busy = _loading = false;
      _alert = error == null ? null : offErrorText(error);
      _results = (
        local: [
          for (final f in out.result.local)
            if (matchesSearch(f.name, brand)) f,
        ],
        online: rankSearchHits(name, out.result.online),
      );
    });
  }

  Future<void> _open(String barcode) async {
    if (_busy) return;
    setState(() {
      _busy = _loading = true;
      _alert = null;
    });
    String? alert;
    try {
      final found = await lookupProduct(
        context,
        ref,
        barcode,
        onLoaded: () => setState(() => _loading = false),
      );
      if (!mounted) return;
      if (found != null) return Navigator.pop(context, found);
    } on OpenFoodFactsException catch (error) {
      alert = offErrorText(error);
    }
    if (!mounted) return;
    setState(() {
      _busy = _loading = false;
      _alert = alert;
    });
  }

  Future<void> _create() async {
    final food = await openFoodEditor(context, name: _name.text.trim());
    if (food == null || !mounted) return;
    Navigator.pop<NewFood>(context, (
      food: food,
      source: FoodSource.manual,
      known: false,
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageFrame(
      title: 'Chercher par nom',
      back: true,
      children: [
        LabeledField(
          label: 'Nom',
          controller: _name,
          search: true,
          onChanged: (_) => setState(() {}),
          onSubmitted: _search,
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Marque (facultatif)',
          controller: _brand,
          search: true,
          onSubmitted: _search,
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _ready && !_busy ? _search : null,
          icon: const Icon(Icons.search_rounded),
          label: const Text('Chercher'),
        ),
        const SizedBox(height: 16),
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Recherche en cours',
              ),
            ),
          ),
        if (_alert != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Semantics(
              liveRegion: true,
              child: Text(_alert!, style: body(15, weight: 700)),
            ),
          ),
        if (_results case final results?) ..._list(results),
        if (_results == null)
          const Text(
            'Le nom et la marque sont envoyés à Open Food Facts, une base de '
            'produits libre et gratuite. Pour un fruit ou un légume, laisse la '
            'marque vide.',
          ),
        if (_results != null)
          OutlinedButton(
            onPressed: _busy ? null : _create,
            child: const Text('Créer à la main'),
          ),
      ],
    ),
  );

  List<Widget> _list(({List<Food> local, List<OffSearchHit> online}) results) {
    final (:local, :online) = results;
    return [
      if (local.isNotEmpty)
        ListBox(
          tone: CardTone.lilas,
          title: 'Déjà dans tes aliments',
          count: local.length,
          children: [
            for (final f in local)
              LightRow(
                title: f.name,
                detail: _macros(f.macros),
                value: '${formatNumber(f.macros.calories)} kcal',
                onTap: () => Navigator.pop<NewFood>(context, (
                  food: f,
                  source: FoodSource.manual,
                  known: true,
                )),
              ),
          ],
        ),
      if (online.isNotEmpty) ...[
        ListBox(
          tone: CardTone.sauge,
          title: 'Résultats',
          count: online.length,
          children: [
            for (final h in online)
              LightRow(
                title: h.name,
                detail: '${h.brand ?? 'Sans marque'}\n${_macros(h.macros!)}',
                value: '${formatNumber(h.macros!.calories)} kcal',
                onTap: () => _open(h.barcode),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            'Pour 100 g ou 100 ml. Les fiches vides ou incohérentes sont '
            'masquées. $openFoodFactsAttribution',
            style: body(13),
          ),
        ),
      ] else if (_alert == null)
        const Padding(
          padding: EdgeInsets.only(bottom: 14),
          child: Text(
            'Aucun produit trouvé avec des valeurs fiables. Essaie un nom plus '
            'court, ou sans la marque.',
          ),
        ),
    ];
  }

  String _macros(Macros m) =>
      '${formatNumber(m.protein)} g prot., '
      '${formatNumber(m.carbohydrates)} g gluc., '
      '${formatNumber(m.fat)} g lip.';
}
