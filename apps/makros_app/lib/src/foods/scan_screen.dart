import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:makros_data/makros_data.dart';

import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/page_frame.dart';
import '../widgets/sheet.dart';
import 'food_sources.dart';
import 'product_lookup.dart';

/// Scanne un code-barres ; rend l'aliment choisi, sans l'enregistrer.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  var _busy = false;

  /// Attente du réseau ; finie dès que la fiche s'ouvre.
  var _loading = false;
  String? _alert;

  /// Dernier code traité : ignoré tant qu'il reste devant la caméra, sinon
  /// sa fiche se rouvrirait dès qu'on la ferme.
  String? _last;
  var _lastSeen = DateTime(0);

  void _seen(String raw) {
    if (!isBarcode(raw)) return; // Lecture partielle : la suivante sera bonne.
    final code = normalizeBarcode(raw);
    final now = DateTime.now();
    final stillThere =
        code == _last && now.difference(_lastSeen).inMilliseconds < 2000;
    if (code == _last || !_busy) _lastSeen = now;
    if (_busy || stillThere) return;
    _last = code;
    _lookup(code);
  }

  Future<void> _lookup(String code) async {
    if (isStoreBarcode(code)) {
      setState(
        () => _alert =
            'Ce code est propre au magasin (rayon à la coupe, balance). '
            'Cherche plutôt l’aliment par son nom.',
      );
      return;
    }
    setState(() {
      _busy = _loading = true;
      _alert = null;
    });
    String? alert;
    try {
      final found = await lookupProduct(
        context,
        ref,
        code,
        onLoaded: () => setState(() => _loading = false),
      );
      if (!mounted) return;
      if (found != null) return Navigator.pop(context, found);
    } on OpenFoodFactsException catch (error) {
      alert = offErrorText(error);
      // Le même produit doit pouvoir être relu.
      _last = null;
    }
    if (!mounted) return;
    _lastSeen = DateTime.now();
    setState(() {
      _busy = _loading = false;
      _alert = alert;
    });
  }

  Future<void> _type() async {
    final code = await openSheet<String>(context, const _CodeSheet());
    if (code != null && mounted && !_busy) await _lookup(code);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageFrame(
      title: 'Scanner un produit',
      back: true,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: ColoredBox(
            color: Palette.encre,
            child: SizedBox(
              height: 330,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ref.watch(barcodeCameraProvider)(_seen),
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 250,
                        height: 170,
                        decoration: BoxDecoration(
                          border: Border.all(color: Palette.lilas, width: 3),
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),
                    ),
                  ),
                  if (_loading)
                    const ColoredBox(
                      color: Palette.voile,
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Palette.creme,
                          semanticsLabel: 'Recherche du produit',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (_alert != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(_alert!, style: body(15, weight: 700)),
          ),
          const SizedBox(height: 12),
        ],
        const Text(
          'Place le code-barres dans le cadre. Seul son numéro est envoyé à '
          'Open Food Facts, une base de produits libre et gratuite.',
        ),
        const SizedBox(height: 14),
        OutlinedButton(
          onPressed: _busy ? null : _type,
          child: const Text('Taper le numéro'),
        ),
      ],
    ),
  );
}

class _CodeSheet extends StatefulWidget {
  const _CodeSheet();

  @override
  State<_CodeSheet> createState() => _CodeSheetState();
}

class _CodeSheetState extends State<_CodeSheet> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _done() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, normalizeBarcode(_code.text));
    }
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: 'Numéro du code-barres',
    subtitle: 'Les 8 ou 13 chiffres sous les barres.',
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: LabeledField(
          label: 'Numéro',
          controller: _code,
          keyboardType: TextInputType.number,
          validator: (v) => isBarcode(v ?? '')
              ? null
              : 'Ce numéro n’est pas valide. Vérifie chaque chiffre.',
          onSubmitted: _done,
          formatters: [FilteringTextInputFormatter.allow(RegExp('[0-9 ]'))],
        ),
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(onPressed: _done, child: const Text('Chercher')),
    ],
  );
}
