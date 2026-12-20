import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'meal_ai_client.dart';

/// OpenRouter (https://openrouter.ai/docs) : chat completions avec sortie
/// structurée (`response_format` json_schema). Les modèles gratuits ont un
/// identifiant qui finit par `:free`.
class OpenRouterClient implements MealAiClient {
  OpenRouterClient({
    required String apiKey,
    required this.model,
    http.Client? httpClient,
    Uri? baseUrl,
  }) : _apiKey = apiKey,
       _http = httpClient ?? http.Client(),
       _base = baseUrl ?? Uri.parse('https://openrouter.ai/api/v1/');

  final String _apiKey;
  final String model;
  final http.Client _http;
  final Uri _base;

  @override
  String get label => 'OpenRouter · $model';

  @override
  AiProvider get provider => AiProvider.openRouter;

  Map<String, String> get _auth => {
    'Authorization': 'Bearer $_apiKey',
    'X-OpenRouter-Title': 'Makros',
  };

  @override
  Future<String> complete({
    required String system,
    required String user,
    required Map<String, Object?> schema,
  }) async {
    final response = await postJson(
      _http,
      _base.resolve('chat/completions'),
      headers: _auth,
      body: {
        'model': model,
        'messages': [
          {'role': 'system', 'content': system},
          {'role': 'user', 'content': user},
        ],
        'response_format': {
          'type': 'json_schema',
          'json_schema': {
            'name': 'meal_plan',
            'strict': true,
            'schema': schema,
          },
        },
      },
    );
    final body = jsonBody(response);
    if (response.statusCode != 200) throw _error(response, body);
    final choices = body?['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiProviderException(AiFailure.provider, 'Réponse vide.');
    }
    final choice = choices.first as Map<String, Object?>;
    switch (choice['finish_reason']) {
      case 'length':
        throw const AiProviderException(
          AiFailure.truncated,
          'Réponse coupée : demande moins de créneaux à la fois.',
        );
      case 'content_filter':
        throw const AiProviderException(
          AiFailure.blocked,
          'Réponse bloquée par le fournisseur.',
        );
    }
    final content = (choice['message'] as Map<String, Object?>?)?['content'];
    if (content is! String || content.trim().isEmpty) {
      throw const AiProviderException(AiFailure.provider, 'Réponse vide.');
    }
    return content;
  }

  /// Consommation de la clé (GET /key) : usage, plafond éventuel de la
  /// clé, compteur quotidien des modèles gratuits.
  Future<OpenRouterKeyInfo> keyInfo() async {
    final http.Response response;
    try {
      response = await _http
          .get(_base.resolve('key'), headers: _auth)
          .timeout(const Duration(seconds: 20));
    } on Exception {
      throw const AiProviderException(AiFailure.network, 'Pas de connexion.');
    }
    final body = jsonBody(response);
    if (response.statusCode != 200) throw _error(response, body);
    final data = body?['data'];
    if (data is! Map<String, Object?>) {
      throw const AiProviderException(AiFailure.provider, 'Réponse illisible.');
    }
    final free = data['free_model_daily_requests'];
    int? count(String key) =>
        free is Map<String, Object?> ? (free[key] as num?)?.toInt() : null;
    return OpenRouterKeyInfo(
      usage: (data['usage'] as num?)?.toDouble() ?? 0,
      limit: (data['limit'] as num?)?.toDouble(),
      limitRemaining: (data['limit_remaining'] as num?)?.toDouble(),
      isFreeTier: data['is_free_tier'] == true,
      freeRequestsUsed: count('used'),
      freeRequestsLimit: count('limit'),
      freeRequestsRemaining: count('remaining'),
    );
  }

  static AiProviderException _error(
    http.Response response,
    Map<String, Object?>? body,
  ) {
    final error = body?['error'];
    final message = error is Map<String, Object?> && error['message'] is String
        ? error['message']! as String
        : 'HTTP ${response.statusCode}';
    return switch (response.statusCode) {
      401 => AiProviderException(AiFailure.invalidKey, message),
      402 || 403 => AiProviderException(AiFailure.quotaExceeded, message),
      429 => AiProviderException(
        AiFailure.rateLimited,
        message,
        retryAfter: retryAfterOf(response),
      ),
      _ => AiProviderException(AiFailure.provider, message),
    };
  }
}

class OpenRouterKeyInfo {
  const OpenRouterKeyInfo({
    required this.usage,
    required this.limit,
    required this.limitRemaining,
    required this.isFreeTier,
    required this.freeRequestsUsed,
    required this.freeRequestsLimit,
    required this.freeRequestsRemaining,
  });

  /// Dépense totale de la clé, en dollars.
  final double usage;

  /// Plafond propre à la clé (pas le solde du compte) ; null sans plafond.
  final double? limit;
  final double? limitRemaining;
  final bool isFreeTier;

  /// Requêtes quotidiennes sur les modèles `:free`.
  final int? freeRequestsUsed;
  final int? freeRequestsLimit;
  final int? freeRequestsRemaining;
}

/// Connexion OpenRouter en un clic (OAuth PKCE) : l'app ouvre
/// [authorizationUrl], reçoit `code` sur son URL de retour, puis l'échange
/// contre une clé avec [exchangeCode]. La clé obtenue est un secret : à
/// garder dans le coffre du téléphone, jamais dans Drift ni Supabase.
class OpenRouterOAuth {
  OpenRouterOAuth({http.Client? httpClient, Uri? baseUrl})
    : _http = httpClient ?? http.Client(),
      _base = baseUrl ?? Uri.parse('https://openrouter.ai/');

  final http.Client _http;
  final Uri _base;

  /// Vérificateur aléatoire (32 octets) et défi S256 associé.
  static ({String verifier, String challenge}) createPkce([Random? random]) {
    final rng = random ?? Random.secure();
    final verifier = _base64Url([
      for (var i = 0; i < 32; i++) rng.nextInt(256),
    ]);
    return (verifier: verifier, challenge: challengeOf(verifier));
  }

  /// Valeur `state` aléatoire (16 octets) : à garder avec le vérificateur
  /// et à comparer à celle reçue au retour, qui doit être identique
  /// (protection contre une connexion forcée par un tiers).
  static String createState([Random? random]) {
    final rng = random ?? Random.secure();
    return _base64Url([for (var i = 0; i < 16; i++) rng.nextInt(256)]);
  }

  /// base64url(SHA-256(verifier)), sans remplissage.
  static String challengeOf(String verifier) =>
      _base64Url(sha256.convert(ascii.encode(verifier)).bytes);

  Uri authorizationUrl({
    required Uri callbackUrl,
    required String challenge,
    required String state,
    String keyLabel = 'Makros',
  }) => _base
      .resolve('auth')
      .replace(
        queryParameters: {
          'callback_url': callbackUrl.toString(),
          'code_challenge': challenge,
          'code_challenge_method': 'S256',
          'state': state,
          'key_label': keyLabel,
        },
      );

  /// Échange le code (usage unique, valable 10 minutes) contre une clé.
  Future<String> exchangeCode({
    required String code,
    required String verifier,
  }) async {
    final response = await postJson(
      _http,
      _base.resolve('api/v1/auth/keys'),
      headers: const {},
      body: {
        'code': code,
        'code_verifier': verifier,
        'code_challenge_method': 'S256',
      },
    );
    final body = jsonBody(response);
    final key = body?['key'];
    if (response.statusCode == 200 && key is String && key.isNotEmpty) {
      return key;
    }
    throw AiProviderException(
      response.statusCode == 403 ? AiFailure.invalidKey : AiFailure.provider,
      'Connexion OpenRouter refusée (HTTP ${response.statusCode}).',
    );
  }

  static String _base64Url(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');
}
