import 'package:flutter/material.dart';

import '../text.dart';
import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/sheet.dart';

/// Ligne à remplir ; sans [unit], aucune quantité n'est demandée.
typedef QuantityLine = ({String name, String? unit});

/// Quantités facultatives : rend null pour chaque champ laissé vide.
class QuantitiesSheet extends StatefulWidget {
  const QuantitiesSheet({
    super.key,
    required this.subtitle,
    required this.lines,
    this.hint,
  });

  final String subtitle;
  final List<QuantityLine> lines;

  /// Affiché dans un champ vide.
  final String? hint;

  @override
  State<QuantitiesSheet> createState() => _QuantitiesSheetState();
}

class _QuantitiesSheetState extends State<QuantitiesSheet> {
  late final _fields = [for (final _ in widget.lines) TextEditingController()];

  @override
  void dispose() {
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  double? _value(TextEditingController field) {
    final value = parseNumber(field.text);
    return value == null || value <= 0 ? null : value;
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: 'Quantités',
    subtitle: widget.subtitle,
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, line) in widget.lines.indexed)
            QuantityField(
              label: line.name,
              semanticsLabel: 'Quantité de ${line.name}',
              unit: line.unit,
              controller: _fields[i],
              hint: widget.hint,
            ),
        ],
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Retour'),
      ),
      FilledButton(
        onPressed: () =>
            Navigator.pop(context, [for (final f in _fields) _value(f)]),
        child: const Text('Ajouter'),
      ),
    ],
  );
}

class QuantityField extends StatelessWidget {
  const QuantityField({
    super.key,
    required this.label,
    required this.semanticsLabel,
    required this.unit,
    required this.controller,
    this.hint,
  });

  final String label;
  final String semanticsLabel;
  final String? unit;
  final TextEditingController controller;
  final String? hint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: Palette.blanc,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        child: Row(
          children: [
            Expanded(child: Text(label, style: body(15, weight: 700))),
            const SizedBox(width: 8),
            if (unit == null)
              Text('Sans quantité', style: body(13))
            else ...[
              SizedBox(
                width: 96,
                child: Semantics(
                  label: semanticsLabel,
                  child: TextField(
                    controller: controller,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [decimalInput],
                    style: body(16, weight: 700),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: hint,
                      hintStyle: body(13, weight: 600),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(unit!, style: body(14, weight: 700)),
            ],
          ],
        ),
      ),
    ),
  );
}
