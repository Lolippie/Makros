import 'package:flutter/material.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

import '../text.dart';
import '../theme.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';
import 'goal_text.dart';
import 'goal_widgets.dart';

/// Semaine habituelle : la liste des sports et leur effet.
class SportEditor extends StatelessWidget {
  const SportEditor({
    super.key,
    required this.sport,
    required this.dailyKcal,
    required this.onChanged,
  });

  final List<UsualSport> sport;

  /// Dépense comptée par jour, en moyenne.
  final double dailyKcal;
  final ValueChanged<List<UsualSport>> onChanged;

  @override
  Widget build(BuildContext context) {
    final minutes = sport.fold(0, (t, s) => t + s.weeklyMinutes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Say(
          'Une semaine habituelle. Makros la répète jusqu’à ce que tu la '
          'changes.',
        ),
        ToneCard(
          tone: CardTone.sauge,
          padding: const EdgeInsets.fromLTRB(10, 18, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        sport.isEmpty
                            ? 'Aucun sport pour l’instant'
                            : 'Chaque semaine',
                        style: display(22),
                      ),
                    ),
                    if (sport.isNotEmpty)
                      Text(durationLabel(minutes), style: display(22)),
                  ],
                ),
              ),
              if (sport.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, 12),
                  child: Text(
                    'C’est possible aussi : ton objectif sera calculé avec '
                    'ta journée seule.',
                  ),
                ),
              for (final (i, s) in sport.indexed)
                OpenRow(
                  title: s.sportType.label,
                  detail: s.detail,
                  onTap: () => _edit(context, i),
                ),
              const SizedBox(height: 4),
              OutlinedButton(
                onPressed: () => _edit(context, null),
                child: const Text('Ajouter un sport'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (sport.isNotEmpty)
          Note(
            'en moyenne. Ta montre affiche peut-être plus : Makros compte '
            'volontairement bas, car ces estimations se trompent souvent.',
            lead: '+ ${kcalLabel(dailyKcal)} par jour',
          ),
        const Say.small(
          'Ne remets pas ici les trajets à pied déjà comptés dans ta journée.',
        ),
      ],
    );
  }

  Future<void> _edit(BuildContext context, int? index) async {
    final result = await openSheet<_SportResult>(
      context,
      _SportSheet(initial: index == null ? null : sport[index]),
    );
    if (result == null) return;
    onChanged([
      for (final (i, s) in sport.indexed)
        if (i != index) s else ?result.sport,
      if (index == null) ?result.sport,
    ]);
  }
}

/// [sport] null : retirer.
typedef _SportResult = ({UsualSport? sport});

class _SportSheet extends StatefulWidget {
  const _SportSheet({this.initial});

  final UsualSport? initial;

  @override
  State<_SportSheet> createState() => _SportSheetState();
}

class _SportSheetState extends State<_SportSheet> {
  static const _shortest = 15;
  static const _longest = 300;

  late var _type = widget.initial?.sportType ?? SportType.gym;
  late var _intensity = widget.initial?.intensity ?? ActivityIntensity.moderate;
  late var _minutes = widget.initial?.durationMinutes ?? 60;
  late final _days = {...?widget.initial?.weekdays};

  void _addMinutes(int value) =>
      setState(() => _minutes = (_minutes + value).clamp(_shortest, _longest));

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: widget.initial?.sportType.label ?? 'Ajouter un sport',
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label('Sport'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final type in SportType.values)
                _Toggle(
                  label: type.label,
                  selected: type == _type,
                  exclusive: true,
                  onTap: () => setState(() => _type = type),
                ),
            ],
          ),
          const SizedBox(height: 14),
          _label('Jours'),
          Row(
            spacing: 4,
            children: [
              for (var d = DateTime.monday; d <= DateTime.sunday; d++)
                Expanded(
                  child: _Toggle(
                    label: weekdayShort(d),
                    semanticLabel: weekdayLong(d),
                    selected: _days.contains(d),
                    onTap: () => setState(
                      () => _days.contains(d) ? _days.remove(d) : _days.add(d),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          StepperRow(
            label: 'Durée',
            value: durationLabel(_minutes),
            less: 'Moins long',
            more: 'Plus long',
            onLess: _minutes > _shortest ? () => _addMinutes(-15) : null,
            onMore: _minutes < _longest ? () => _addMinutes(15) : null,
          ),
          const SizedBox(height: 8),
          _label('Effort'),
          for (final intensity in ActivityIntensity.values)
            ChoiceRow(
              title: intensity.label,
              detail: intensity.hint(_type),
              selected: intensity == _intensity,
              onTap: () => setState(() => _intensity = intensity),
            ),
          if (widget.initial != null) ...[
            const SizedBox(height: 4),
            OutlinedButton(
              onPressed: () =>
                  Navigator.pop<_SportResult>(context, (sport: null)),
              child: const Text('Retirer ce sport'),
            ),
          ],
        ],
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: _days.isEmpty
            ? null
            : () => Navigator.pop<_SportResult>(context, (
                sport: UsualSport(
                  sportType: _type,
                  intensity: _intensity,
                  durationMinutes: _minutes,
                  weekdays: _days.toList()..sort(),
                ),
              )),
        child: Text(_days.isEmpty ? 'Choisis un jour' : 'Enregistrer'),
      ),
    ],
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
    child: Text(text, style: body(14, weight: 600)),
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.label,
    this.semanticLabel,
    required this.selected,
    this.exclusive = false,
    required this.onTap,
  });

  final String label;
  final String? semanticLabel;
  final bool selected;

  /// Un seul choix possible parmi les boutons voisins.
  final bool exclusive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: semanticLabel ?? label,
    excludeSemantics: true,
    inMutuallyExclusiveGroup: exclusive,
    selected: selected,
    onTap: onTap,
    child: Material(
      color: selected ? Palette.encre : Palette.blanc,
      borderRadius: BorderRadius.circular(exclusive ? 24 : 16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.symmetric(horizontal: exclusive ? 16 : 4),
          child: Center(
            widthFactor: exclusive ? 1 : null,
            heightFactor: 1,
            child: FittedBox(
              fit: BoxFit.scaleDown,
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
      ),
    ),
  );
}
