import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../theme.dart';

class SlideAction {
  const SlideAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.dark = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool dark;
}

/// Ligne à glisser vers la gauche. Le bouton ⋯ passé à [builder] ouvre les
/// mêmes actions sans glisser.
class SlideRow extends StatelessWidget {
  const SlideRow({
    super.key,
    required this.name,
    required this.actions,
    required this.builder,
    required this.radius,
  });

  final String name;
  final List<SlideAction> actions;
  final Widget Function(Widget menu) builder;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Slidable(
      groupTag: 'liste',
      endActionPane: ActionPane(
        motion: const BehindMotion(),
        extentRatio: actions.length == 1 ? .3 : .56,
        children: [
          for (final a in actions)
            CustomSlidableAction(
              onPressed: (_) => a.onPressed(),
              padding: EdgeInsets.zero,
              backgroundColor: a.dark ? Palette.encre : Palette.creme,
              foregroundColor: a.dark ? Palette.creme : Palette.encre,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(a.icon, size: 22),
                  const SizedBox(height: 3),
                  Text(a.label, maxLines: 1, style: body(12, weight: 700)),
                ],
              ),
            ),
        ],
      ),
      child: Builder(
        builder: (context) => builder(
          IconButton(
            tooltip: 'Actions pour $name',
            onPressed: () {
              final slidable = Slidable.of(context)!;
              slidable.ratio == 0
                  ? slidable.openEndActionPane()
                  : slidable.close();
            },
            icon: const Icon(Icons.more_horiz_rounded),
          ),
        ),
      ),
    ),
  );
}
