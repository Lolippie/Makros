import 'package:flutter/material.dart';

import '../theme.dart';

/// Ouvre une feuille en bas de l'écran.
Future<T?> openSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => child,
    );

/// Titre, contenu et boutons fixes d'une feuille ; suit le clavier.
class SheetFrame extends StatelessWidget {
  const SheetFrame({
    super.key,
    required this.title,
    this.subtitle,
    required this.content,
    required this.actions,
    this.tall = false,
  });

  final String title;
  final String? subtitle;

  /// Contenu défilant.
  final Widget content;
  final List<Widget> actions;

  /// Prend toute la hauteur, pour que la liste ne saute pas en cherchant.
  final bool tall;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 22, 14, 12),
        child: LayoutBuilder(
          builder: (context, constraints) => Column(
            mainAxisSize: tall ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Défile aussi en gros texte, pour laisser la place au contenu.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight * .4,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(title, style: display(24)),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 6),
                        Text(subtitle!),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Flexible(
                fit: tall ? FlexFit.tight : FlexFit.loose,
                child: content,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (i, action) in actions.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: action),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Exécute [action], puis propose d'annuler. Une erreur est dite, pas cachée.
Future<void> runWithUndo(
  BuildContext context,
  String done,
  Future<Future<void> Function()?> Function() action, {
  bool besideButton = false,
  bool aboveButton = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void show(String text, [Future<void> Function()? undo]) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        persist: false,
        duration: const Duration(seconds: 6),
        margin: EdgeInsets.fromLTRB(
          14,
          0,
          besideButton ? 88 : 14,
          aboveButton ? 84 : 20,
        ),
        action: undo == null
            ? null
            : SnackBarAction(
                label: 'Annuler',
                onPressed: () async {
                  try {
                    await undo();
                  } catch (error, stack) {
                    _report(error, stack);
                    show('Annulation impossible. Réessaie.');
                  }
                },
              ),
      ),
    );
  try {
    show(done, await action());
  } catch (error, stack) {
    _report(error, stack);
    show('Enregistrement impossible. Réessaie.');
  }
}

/// Message court, sans action.
void showInfo(
  ScaffoldMessengerState messenger,
  String text, {
  bool besideButton = false,
  bool aboveButton = false,
}) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(text),
      margin: EdgeInsets.fromLTRB(
        14,
        0,
        besideButton ? 88 : 14,
        aboveButton ? 84 : 20,
      ),
    ),
  );

/// Exécute [action] ; en cas d'erreur, le dit et rend null.
Future<T?> attempt<T extends Object>(
  BuildContext context,
  Future<T> Function() action, {
  bool aboveButton = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    return await action();
  } catch (error, stack) {
    _report(error, stack);
    showInfo(
      messenger,
      'Enregistrement impossible. Réessaie.',
      aboveButton: aboveButton,
    );
    return null;
  }
}

void _report(Object error, StackTrace stack) => FlutterError.reportError(
  FlutterErrorDetails(exception: error, stack: stack, library: 'makros'),
);
