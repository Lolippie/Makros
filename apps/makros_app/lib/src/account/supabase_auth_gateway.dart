import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:makros_data/makros_data.dart';
import 'package:supabase/supabase.dart';

import 'auth_gateway.dart';

const _url = String.fromEnvironment('SUPABASE_URL');
const _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
const _googleClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

/// Null si l'app a été construite sans adresse Supabase : elle reste alors
/// entièrement locale.
Future<AuthGateway?> openAuthGateway() async {
  if (_url.isEmpty || _anonKey.isEmpty) return null;
  final gateway = SupabaseAuthGateway(
    SupabaseClient(
      _url,
      _anonKey,
      // Codes saisis dans l'app, aucun lien de retour : pas besoin de PKCE.
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    ),
    const FlutterSecureStorage(),
    googleClientId: _googleClientId,
  );
  await gateway._restore();
  return gateway;
}

class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this._client, this._vault, {this.googleClientId = ''}) {
    // La session (jetons compris) ne vit que dans le coffre sécurisé.
    _client.auth.onAuthStateChange.listen((state) {
      final session = state.session;
      if (state.event == AuthChangeEvent.signedOut) {
        _store(null);
        _signedOut.add(null);
      } else if (session != null) {
        _store(jsonEncode(session.toJson()));
      }
    }, onError: (_) {}); // Déjà remontée par l'appel concerné.
  }

  static const _sessionKey = 'supabase_session';

  final SupabaseClient _client;
  final FlutterSecureStorage _vault;
  final String googleClientId;
  final _signedOut = StreamController<void>.broadcast();
  Future<void> _writes = Future.value();
  Future<void>? _googleReady;

  void _store(String? session) => _writes = _writes.then((_) async {
    try {
      session == null
          ? await _vault.delete(key: _sessionKey)
          : await _vault.write(key: _sessionKey, value: session);
    } catch (error) {
      // Coffre indisponible : il faudra se reconnecter au prochain lancement.
      debugPrint('Session non enregistrée (${error.runtimeType}).');
    }
  });

  Future<void> _restore() async {
    try {
      final stored = await _vault.read(key: _sessionKey);
      if (stored != null) await _client.auth.setInitialSession(stored);
    } catch (error) {
      debugPrint('Session illisible (${error.runtimeType}).');
      _store(null);
    }
  }

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  String? get email => _client.auth.currentUser?.email;

  @override
  Stream<void> get signedOut => _signedOut.stream;

  @override
  bool get googleAvailable =>
      googleClientId.isNotEmpty && GoogleSignIn.instance.supportsAuthenticate();

  @override
  Future<bool> signInWithGoogle() => _guard(() async {
    final google = GoogleSignIn.instance;
    try {
      await (_googleReady ??= google.initialize(
        serverClientId: googleClientId,
      ));
      final idToken = (await google.authenticate()).authentication.idToken;
      if (idToken == null) throw AuthFailure.google;
      await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
      return true;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return false;
      debugPrint('Google : ${error.code.name}');
      throw AuthFailure.google;
    }
  });

  @override
  Future<void> signIn(String email, String password) => _guard(
    () => _client.auth.signInWithPassword(email: email, password: password),
  );

  @override
  Future<bool> signUp(String email, String password) => _guard(() async {
    final response = await _client.auth.signUp(
      email: email,
      password: password,
    );
    return response.session == null;
  });

  @override
  Future<void> confirmSignUp(String email, String code) => _guard(
    () =>
        _client.auth.verifyOTP(email: email, token: code, type: OtpType.signup),
  );

  @override
  Future<void> resendSignUpCode(String email) =>
      _guard(() => _client.auth.resend(email: email, type: OtpType.signup));

  @override
  Future<void> sendRecoveryCode(String email) =>
      _guard(() => _client.auth.resetPasswordForEmail(email));

  @override
  Future<void> confirmRecovery(String email, String code) => _guard(
    () => _client.auth.verifyOTP(
      email: email,
      token: code,
      type: OtpType.recovery,
    ),
  );

  @override
  Future<void> updatePassword(String password) =>
      _guard(() => _client.auth.updateUser(UserAttributes(password: password)));

  @override
  Future<void> signOut() async {
    try {
      // La session locale est fermée avant l'appel au serveur.
      await _client.auth.signOut();
    } catch (error) {
      debugPrint('Déconnexion locale seulement (${error.runtimeType}).');
    }
    if (_googleReady != null) {
      try {
        // Pour que Google repropose le choix du compte.
        await GoogleSignIn.instance.signOut();
      } catch (error) {
        debugPrint('Google encore connecté (${error.runtimeType}).');
      }
    }
    await _writes;
  }

  @override
  RemoteStore remoteStore(MakrosDatabase database) =>
      SupabaseRemoteStore.forDatabase(_client, database);

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AuthFailure {
      rethrow;
    } on AuthRetryableFetchException {
      throw AuthFailure.network;
    } on AuthException catch (error) {
      debugPrint('Connexion refusée : ${error.code ?? error.statusCode}');
      throw authFailureFor(error);
    } catch (error) {
      debugPrint('Connexion impossible (${error.runtimeType}).');
      throw AuthFailure.unknown;
    }
  }
}

@visibleForTesting
AuthFailure authFailureFor(AuthException error) => switch (error.code) {
  'invalid_credentials' => AuthFailure.credentials,
  'email_not_confirmed' => AuthFailure.emailNotConfirmed,
  'otp_expired' => AuthFailure.code,
  'weak_password' => AuthFailure.weakPassword,
  'same_password' => AuthFailure.samePassword,
  'over_request_rate_limit' ||
  'over_email_send_rate_limit' => AuthFailure.tooMany,
  'signup_disabled' ||
  'provider_disabled' ||
  'otp_disabled' ||
  'email_provider_disabled' => AuthFailure.unavailable,
  _ when error.statusCode == '429' => AuthFailure.tooMany,
  _ => AuthFailure.unknown,
};
