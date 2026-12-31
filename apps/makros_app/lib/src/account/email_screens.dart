import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme.dart';
import 'auth_gateway.dart';
import 'form_page.dart';
import 'policy_sheet.dart';

Route<void> _route(Widget page) =>
    MaterialPageRoute<void>(builder: (_) => page);

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen>
    with AccountAction {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _signIn() => submit(() async {
    final email = _email.text.trim();
    try {
      await gateway.signIn(email, _password.text);
    } on AuthFailure catch (failure) {
      if (failure != AuthFailure.emailNotConfirmed) rethrow;
      // Inscription restée en route : on reprend au code.
      await gateway.resendSignUpCode(email);
      if (mounted) {
        await Navigator.push(
          context,
          _route(CodeScreen(email: email, recovery: false)),
        );
      }
      return;
    }
    await finish();
  });

  @override
  Widget build(BuildContext context) => FormPage(
    formKey: formKey,
    title: 'Se connecter',
    intro: const TextSpan(text: 'Avec l’adresse de ton compte Makros.'),
    alert: alert,
    footer: FormFooter(
      question: 'Pas encore de compte ?',
      action: LinkButton(
        label: 'Créer un compte',
        onPressed: busy
            ? null
            : () => Navigator.pushReplacement(
                context,
                _route(const SignUpScreen()),
              ),
      ),
    ),
    children: [
      EmailField(controller: _email),
      const SizedBox(height: 14),
      PasswordField(controller: _password, isNew: false, onSubmitted: _signIn),
      Align(
        alignment: Alignment.centerLeft,
        child: Transform.translate(
          offset: const Offset(-12, 0),
          child: LinkButton(
            label: 'Mot de passe oublié ?',
            onPressed: busy
                ? null
                : () => Navigator.push(
                    context,
                    _route(ForgotPasswordScreen(email: _email.text.trim())),
                  ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      FilledButton(
        onPressed: busy ? null : _signIn,
        child: Text(busy ? 'Connexion…' : 'Se connecter'),
      ),
    ],
  );
}

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen>
    with AccountAction {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _signUp() => submit(() async {
    if (!await askPrivacyPolicy(context, ref)) return;
    final email = _email.text.trim();
    if (!await gateway.signUp(email, _password.text)) return finish();
    if (mounted) {
      await Navigator.push(
        context,
        _route(CodeScreen(email: email, recovery: false)),
      );
    }
  });

  @override
  Widget build(BuildContext context) => FormPage(
    formKey: formKey,
    title: 'Créer un compte',
    intro: const TextSpan(text: 'Ce que tu as déjà noté sera gardé.'),
    alert: alert,
    footer: FormFooter(
      question: 'Déjà un compte ?',
      action: LinkButton(
        label: 'Se connecter',
        onPressed: busy
            ? null
            : () => Navigator.pushReplacement(
                context,
                _route(const SignInScreen()),
              ),
      ),
    ),
    children: [
      EmailField(controller: _email),
      const SizedBox(height: 14),
      PasswordField(controller: _password, isNew: true, onSubmitted: _signUp),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: busy ? null : _signUp,
        child: Text(busy ? 'Création…' : 'Créer mon compte'),
      ),
    ],
  );
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});

  final String email;

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen>
    with AccountAction {
  late final _email = TextEditingController(text: widget.email);

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _send() => submit(() async {
    final email = _email.text.trim();
    await gateway.sendRecoveryCode(email);
    if (mounted) {
      await Navigator.push(
        context,
        _route(CodeScreen(email: email, recovery: true)),
      );
    }
  });

  @override
  Widget build(BuildContext context) => FormPage(
    formKey: formKey,
    title: 'Mot de passe oublié',
    intro: const TextSpan(
      text:
          'Donne ton adresse : tu recevras un code pour en choisir un '
          'nouveau.',
    ),
    alert: alert,
    children: [
      EmailField(controller: _email, onSubmitted: _send),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: busy ? null : _send,
        child: Text(busy ? 'Envoi…' : 'Recevoir un code'),
      ),
    ],
  );
}

/// Code à 6 chiffres reçu par e-mail : inscription ou mot de passe oublié.
class CodeScreen extends ConsumerStatefulWidget {
  const CodeScreen({super.key, required this.email, required this.recovery});

  final String email;
  final bool recovery;

  @override
  ConsumerState<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends ConsumerState<CodeScreen> with AccountAction {
  static const _length = 6;
  static const _resendDelay = 60;

  final _code = TextEditingController();
  Timer? _ticker;
  var _wait = 0;

  @override
  void initState() {
    super.initState();
    _startWait();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startWait() {
    _ticker?.cancel();
    final end = DateTime.now().add(const Duration(seconds: _resendDelay));
    _wait = _resendDelay;
    // Calculé depuis l'heure de fin : juste au retour de la boîte mail.
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      final left = (end.difference(DateTime.now()).inMilliseconds / 1000)
          .ceil()
          .clamp(0, _resendDelay);
      if (left == 0) timer.cancel();
      setState(() => _wait = left);
    });
  }

  bool get _complete => _code.text.length == _length;

  void _confirm() {
    if (!_complete) return;
    submit(() async {
      if (!widget.recovery) {
        await gateway.confirmSignUp(widget.email, _code.text);
        return finish();
      }
      await gateway.confirmRecovery(widget.email, _code.text);
      if (mounted) {
        await Navigator.pushReplacement(
          context,
          _route(const NewPasswordScreen()),
        );
      }
    });
  }

  void _resend() => submit(() async {
    widget.recovery
        ? await gateway.sendRecoveryCode(widget.email)
        : await gateway.resendSignUpCode(widget.email);
    if (!mounted) return;
    _code.clear();
    setState(_startWait);
  });

  @override
  Widget build(BuildContext context) => FormPage(
    formKey: formKey,
    title: 'Entre le code',
    intro: TextSpan(
      children: [
        TextSpan(
          text: widget.recovery
              ? 'Si un compte existe avec '
              : 'Nous l’avons envoyé à ',
        ),
        TextSpan(text: widget.email, style: body(16, weight: 700)),
        TextSpan(
          text: widget.recovery
              ? ', un code à 6 chiffres vient d’y arriver. Regarde aussi les '
                    'indésirables.'
              : '. Regarde aussi les indésirables. Rien reçu ? Tu as '
                    'peut-être déjà un compte : essaie de te connecter.',
        ),
      ],
    ),
    alert: alert,
    children: [
      Semantics(
        label: 'Code à 6 chiffres',
        child: TextField(
          controller: _code,
          autofocus: true,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(_length),
          ],
          textAlign: TextAlign.center,
          style: display(34, tracking: .28),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _confirm(),
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(vertical: 17),
          ),
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: busy || !_complete ? null : _confirm,
        child: Text(busy ? 'Un instant…' : 'Valider'),
      ),
      const SizedBox(height: 4),
      LinkButton(
        label: _wait > 0
            ? 'Renvoyer un code dans $_wait s'
            : 'Renvoyer un code',
        onPressed: busy || _wait > 0 ? null : _resend,
      ),
    ],
  );
}

class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({super.key});

  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends ConsumerState<NewPasswordScreen>
    with AccountAction {
  final _password = TextEditingController();
  bool _saved = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _save() => submit(() async {
    // Si le rattachement échoue, un second essai ne rechange pas le mot de
    // passe : le serveur refuserait le même.
    if (!_saved) await gateway.updatePassword(_password.text);
    _saved = true;
    await finish();
  });

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    // Le code a ouvert une session : la fermer si on abandonne.
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) unawaited(gateway.signOut());
    },
    child: FormPage(
      formKey: formKey,
      title: 'Nouveau mot de passe',
      intro: const TextSpan(
        text: 'Il remplace l’ancien sur tous tes appareils.',
      ),
      alert: alert,
      children: [
        PasswordField(
          controller: _password,
          isNew: true,
          label: 'Nouveau mot de passe',
          onSubmitted: _save,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : _save,
          child: Text(busy ? 'Enregistrement…' : 'Enregistrer et me connecter'),
        ),
      ],
    ),
  );
}
