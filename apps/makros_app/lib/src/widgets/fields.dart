import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:makros_models/models.dart';

import '../text.dart';
import '../theme.dart';

final decimalInput = FilteringTextInputFormatter.allow(RegExp('[0-9.,]'));

/// Champ avec son libellé au-dessus.
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    this.controller,
    this.onChanged,
    this.validator,
    this.decimal = false,
    this.search = false,
    this.capitalize = false,
    this.keyboardType,
    this.autofillHints,
    this.obscured = false,
    this.suffix,
    this.helper,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;
  final bool decimal;
  final bool search;
  final bool capitalize;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;

  /// Mot de passe masqué.
  final bool obscured;
  final Widget? suffix;
  final String? helper;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ExcludeSemantics(child: Text(label, style: body(14, weight: 600))),
      const SizedBox(height: 4),
      Semantics(
        label: label,
        child: TextFormField(
          controller: controller,
          onChanged: onChanged,
          validator: validator,
          autocorrect: !search && autofillHints == null,
          enableSuggestions: autofillHints == null,
          autofillHints: autofillHints,
          obscureText: obscured,
          onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
          textCapitalization: capitalize
              ? TextCapitalization.sentences
              : TextCapitalization.none,
          keyboardType:
              keyboardType ??
              (decimal
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text),
          inputFormatters: [if (decimal) decimalInput],
          textInputAction: search
              ? TextInputAction.search
              : autofillHints != null && onSubmitted == null
              ? TextInputAction.next
              : null,
          style: body(16),
          decoration: InputDecoration(
            suffixIcon: suffix,
            helperText: helper,
            helperStyle: body(13).copyWith(color: Palette.encre),
          ),
        ),
      ),
    ],
  );
}

/// Choix exclusif en forme de pilule (Tous / Favoris, 100 g / 100 ml).
class PillTabs extends StatelessWidget {
  const PillTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.blanc,
    shape: const StadiumBorder(),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final (i, label) in labels.indexed)
            Expanded(
              child: _Pill(
                label: label,
                selected: i == selected,
                onTap: () => onSelected(i),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Repas de destination.
class MealTypePicker extends StatelessWidget {
  const MealTypePicker({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final MealType selected;
  final ValueChanged<MealType> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final type in mealsOfDay)
        IntrinsicWidth(
          child: _Pill(
            label: type.label,
            selected: type == selected,
            background: Palette.blanc,
            onTap: () => onSelected(type),
          ),
        ),
    ],
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.background = Colors.transparent,
  });

  final String label;
  final bool selected;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? Palette.encre : background,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          child: Text(
            label,
            style: body(
              14,
              weight: 700,
            ).copyWith(color: selected ? Palette.creme : Palette.encre),
          ),
        ),
      ),
    ),
  );
}
