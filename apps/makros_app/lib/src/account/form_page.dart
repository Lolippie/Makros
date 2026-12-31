import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme.dart';
import '../widgets/fields.dart';
import '../widgets/tone.dart';
import 'account.dart';
import 'auth_gateway.dart';
import 'connected_screen.dart';

/// Envoi d'un formulaire de compte : une action à la fois, erreur affichée.
mixin AccountAction<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final formKey = GlobalKey<FormState>();
  bool busy = false;
  String? alert;

  AuthGateway get gateway => ref.read(authGatewayProvider)!;

  Future<void> submit(Future<void> Function() action) async {
    if (busy || !(formKey.currentState?.validate() ?? true)) return;
    setState(() {
      busy = true;
      alert = null;
    });
    String? problem;
    try {
      await action();
    } on AuthFailure catch (failure) {
      problem = failure.message;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'makros'),
      );
      problem = AuthFailure.unknown.message;
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      alert = problem;
    });
  }

  /// Rattache ce téléphone au compte connecté, puis le confirme.
  Future<void> finish() async {
    // L'écran d'origine peut disparaître pendant le rattachement.
    final navigator = Navigator.of(context);
    await ref.read(accountProvider.notifier).attach();
    TextInput.finishAutofillContext();
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const ConnectedScreen()),
      (route) => route.isFirst,
    );
  }
}

/// Écran de formulaire : bulles de fond, retour, titre, champs et pied.
class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.formKey,
    required this.title,
    required this.intro,
    required this.children,
    this.alert,
    this.footer,
  });

  final GlobalKey<FormState> formKey;
  final String title;
  final InlineSpan intro;
  final String? alert;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Scaffold(
    // Icônes d'état sombres sur le fond crème.
    body: AnnotatedRegion(
      value: SystemUiOverlayStyle.dark,
      child: CustomPaint(
        painter: const BubblesPainter(screenBubbles),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      child: AutofillGroup(
                        child: Form(
                          key: formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Transform.translate(
                                  offset: const Offset(-12, 0),
                                  child: IconButton(
                                    tooltip: 'Retour',
                                    onPressed: () =>
                                        Navigator.maybePop(context),
                                    icon: const Icon(Icons.arrow_back_rounded),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  style: display(38, tracking: -.035),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text.rich(intro, style: body(16)),
                              const SizedBox(height: 22),
                              if (alert != null) ...[
                                AccountAlert(alert!),
                                const SizedBox(height: 16),
                              ],
                              ...children,
                              if (footer != null) ...[
                                const Spacer(),
                                const SizedBox(height: 18),
                                footer!,
                              ],
                            ],
                          ),
                        ),
                      ),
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

/// Problème à lire, avec ce qu'il faut faire.
class AccountAlert extends StatelessWidget {
  const AccountAlert(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: ToneCard(
      tone: CardTone.lilas,
      radius: 16,
      bubbles: false,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: body(14, weight: 600))),
        ],
      ),
    ),
  );
}

class EmailField extends StatelessWidget {
  const EmailField({super.key, required this.controller, this.onSubmitted});

  final TextEditingController controller;
  final VoidCallback? onSubmitted;

  static final _pattern = RegExp(r'^\S+@\S+\.\S+$');

  @override
  Widget build(BuildContext context) => LabeledField(
    label: 'Adresse e-mail',
    controller: controller,
    keyboardType: TextInputType.emailAddress,
    autofillHints: const [AutofillHints.email],
    onSubmitted: onSubmitted,
    validator: (value) => _pattern.hasMatch(value!.trim())
        ? null
        : 'Indique une adresse complète, comme nom@exemple.fr.',
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.isNew,
    this.label = 'Mot de passe',
    this.onSubmitted,
  });

  final TextEditingController controller;

  /// Mot de passe à créer : longueur minimale rappelée et vérifiée.
  final bool isNew;
  final String label;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) => LabeledField(
    label: widget.label,
    controller: widget.controller,
    keyboardType: _obscured
        ? TextInputType.text
        : TextInputType.visiblePassword,
    autofillHints: [
      widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
    ],
    obscured: _obscured,
    helper: widget.isNew ? '8 caractères au moins.' : null,
    onSubmitted: widget.onSubmitted,
    validator: (value) => widget.isNew
        ? (value!.length < 8 ? 'Il manque des caractères : 8 au moins.' : null)
        : (value!.isEmpty ? 'Indique ton mot de passe.' : null),
    suffix: IconButton(
      tooltip: _obscured
          ? 'Afficher le mot de passe'
          : 'Masquer le mot de passe',
      onPressed: () => setState(() => _obscured = !_obscured),
      icon: Icon(
        _obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      ),
    ),
  );
}

/// « Pas encore de compte ? Créer un compte ».
class FormFooter extends StatelessWidget {
  const FormFooter({super.key, required this.question, required this.action});

  final String question;
  final Widget action;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(question, style: body(15), textAlign: TextAlign.center),
      action,
    ],
  );
}
