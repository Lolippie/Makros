import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/account.dart';
import '../account/policy_sheet.dart';
import '../account/sign_out_sheet.dart';
import '../account/welcome_screen.dart';
import '../foods/foods_screen.dart';
import '../data/providers.dart';
import '../goals/goal_flow.dart';
import '../goals/profile_screen.dart';
import '../goals/profile_state.dart';
import '../pantry/pantry_screen.dart';
import '../planning/week_screen.dart';
import '../recipes/recipes_screen.dart';
import '../shopping/shopping_screen.dart';
import '../theme.dart';
import '../today/today_screen.dart';
import '../widgets/sheet.dart';
import '../widgets/tone.dart';

enum Section {
  today('Aujourd’hui'),
  recipes('Plats'),
  foods('Aliments'),
  mealWeek('Semaine de repas'),
  pantry('Garde-manger'),
  shopping('Courses'),
  profile('Profil et objectifs');

  const Section(this.label);

  final String label;
}

/// Tout nouvel écran se range dans Nourriture, Sport, Suivi ou Compte. Une
/// catégorie n'apparaît qu'avec son premier écran.
const _menu = {
  'Nourriture': [
    Section.today,
    Section.recipes,
    Section.foods,
    Section.mealWeek,
    Section.pantry,
    Section.shopping,
  ],
  'Compte': [Section.profile],
};

/// Écran courant et menu. Le retour ramène toujours à Aujourd'hui.
class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  var _section = Section.today;

  @override
  void initState() {
    super.initState();
    ref.listenManual(targetUpkeepProvider, fireImmediately: true, (_, state) {
      if (state case AsyncError(:final error, :final stackTrace)) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'makros',
          ),
        );
      }
    });
    // Compte sans accord sur la version actuelle de la politique : rien
    // n'est envoyé tant que la question n'a pas de réponse.
    ref.listenManual(syncProvider, fireImmediately: true, (_, status) {
      if (status != SyncStatus.policyRequired) return;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final accepted = await askPrivacyPolicy(context, ref);
        if (accepted && mounted) await ref.read(syncProvider.notifier).run();
      });
    });
  }

  /// Sans objectif, le profil commence par en définir un.
  Future<void> _open(Section section) async {
    if (section != Section.profile) return _go(section);
    final goal = await ref.read(goalProvider.future);
    if (!mounted) return;
    if (goal != null) return _go(section);
    final message = await openGoalFlow(context);
    if (message == null || !mounted) return;
    _go(Section.today);
    showInfo(ScaffoldMessenger.of(context), message, besideButton: true);
  }

  void _go(Section section) {
    if (section == _section) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _section = section);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _section == Section.today,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _section != Section.today) _go(Section.today);
    },
    child: AnnotatedRegion(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        drawerScrimColor: Palette.voile,
        drawer: _MenuDrawer(current: _section, onSelected: _open),
        body: switch (_section) {
          Section.today => const TodayScreen(),
          Section.recipes => const RecipesScreen(),
          Section.foods => const FoodsScreen(),
          Section.mealWeek => WeekScreen(
            onShopping: () => _go(Section.shopping),
          ),
          Section.pantry => PantryScreen(
            onPlanned: () => _go(Section.mealWeek),
          ),
          Section.shopping => const ShoppingScreen(),
          Section.profile => ProfileScreen(onStopped: () => _go(Section.today)),
        },
      ),
    ),
  );
}

class _MenuDrawer extends ConsumerWidget {
  const _MenuDrawer({required this.current, required this.onSelected});

  final Section current;
  final ValueChanged<Section> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = _accountItems(context, ref);
    return Drawer(
      width: (MediaQuery.sizeOf(context).width - 44).clamp(0, 360),
      backgroundColor: Palette.foret,
      shape: const RoundedRectangleBorder(),
      semanticLabel: 'Menu',
      child: CustomPaint(
        painter: const BubblesPainter(menuBubbles),
        child: OnTone(
          tone: CardTone.foret,
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              children: [
                Row(
                  children: [
                    const SizedBox(width: 6),
                    Expanded(child: Text('Makros', style: display(24))),
                    IconButton(
                      tooltip: 'Fermer le menu',
                      color: Palette.creme,
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                for (final MapEntry(key: title, value: sections)
                    in _menu.entries)
                  if (sections.isNotEmpty || account.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                      child: Semantics(
                        header: true,
                        child: Text(title, style: body(14, weight: 600)),
                      ),
                    ),
                    for (final section in sections)
                      _item(
                        section.label,
                        selected: section == current,
                        onTap: () {
                          Navigator.pop(context);
                          onSelected(section);
                        },
                      ),
                    if (title == 'Compte') ...account,
                    const SizedBox(height: 8),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _accountItems(BuildContext context, WidgetRef ref) {
    final navigator = Navigator.of(context);
    if (ref.watch(accountProvider) != null) {
      return [
        _item(
          'Se déconnecter',
          onTap: () {
            navigator.pop();
            openSheet<void>(navigator.context, const SignOutSheet());
          },
        ),
      ];
    }
    return [
      if (ref.watch(canSignInProvider))
        _item(
          'Se connecter',
          onTap: () {
            navigator.pop();
            navigator.push(
              MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
            );
          },
        ),
    ];
  }

  Widget _item(
    String label, {
    bool selected = false,
    required VoidCallback onTap,
  }) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? Palette.creme : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            label,
            style: display(21)
                .copyWith(color: selected ? Palette.encre : Palette.creme),
          ),
        ),
      ),
    ),
  );
}
