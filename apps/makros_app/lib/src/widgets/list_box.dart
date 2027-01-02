import 'package:flutter/material.dart';

import '../theme.dart';
import 'tone.dart';

/// Carte colorée avec un titre, un compte et des lignes claires.
class ListBox extends StatelessWidget {
  const ListBox({
    super.key,
    required this.tone,
    required this.title,
    this.count,
    this.text,
    this.children = const [],
  });

  final CardTone tone;
  final String title;
  final int? count;
  final String? text;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: ToneCard(
      tone: tone,
      padding: const EdgeInsets.fromLTRB(10, 20, 10, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: display(22)),
                  ),
                ),
                if (count != null) Text('$count', style: display(22)),
              ],
            ),
          ),
          if (text != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Text(text!),
            ),
          ...children,
        ],
      ),
    ),
  );
}

/// Ligne claire : titre, précision et valeur à droite.
class LightRow extends StatelessWidget {
  const LightRow({
    super.key,
    required this.title,
    this.detail,
    this.value,
    this.onTap,
    this.leading,
    this.trailing,
    this.mark,
    this.struck = false,
    this.color = Palette.blanc,
  });

  final String title;
  final String? detail;
  final String? value;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? trailing;

  /// À droite de la valeur, dans la zone touchable.
  final Widget? mark;
  final bool struck;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: color,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: OnTone(
        tone: CardTone.blanc,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onTap,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 60),
                  padding: EdgeInsets.fromLTRB(
                    14,
                    8,
                    trailing == null ? 14 : 4,
                    8,
                  ),
                  child: Row(
                    children: [
                      if (leading != null) ...[
                        leading!,
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              style: body(15, weight: 700).copyWith(
                                decoration: struck
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            if (detail != null) Text(detail!, style: body(13)),
                          ],
                        ),
                      ),
                      if (value != null) ...[
                        const SizedBox(width: 10),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .4,
                          ),
                          child: Text(
                            value!,
                            textAlign: TextAlign.end,
                            style: body(14, weight: 700),
                          ),
                        ),
                      ],
                      if (mark != null) ...[const SizedBox(width: 10), mark!],
                    ],
                  ),
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    ),
  );
}

/// Ligne avec un interrupteur.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    this.detail,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: LightRow(
      title: title,
      detail: detail,
      onTap: () => onChanged(!value),
      trailing: Padding(
        padding: const EdgeInsets.only(right: 10),
        child: Switch(
          value: value,
          onChanged: onChanged,
          thumbColor: const WidgetStatePropertyAll(Palette.encre),
          trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Palette.sauge
                : Palette.blanc,
          ),
          trackOutlineColor: const WidgetStatePropertyAll(Palette.encre),
        ),
      ),
    ),
  );
}
