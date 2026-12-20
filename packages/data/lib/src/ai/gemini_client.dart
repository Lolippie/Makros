import 'package:http/http.dart' as http;

import 'meal_ai_client.dart';

/// Gemini (Google AI Studio), API `generateContent` avec sortie JSON
/// (`responseMimeType` + `responseJsonSchema`). Sur l'offre gratuite, Google
/// indique que le contenu peut servir à améliorer ses produits : l'app doit
/// le signaler avant la première utilisation.
class GeminiClient implements MealAiClient {
  GeminiClient({
    required String apiKey,
    this.model = defaultModel,
    http.Client? httpClient,
    Uri? baseUrl,
  }) : _apiKey = apiKey,
       _http = httpClient ?? http.Client(),
       _base =
           baseUrl ??
           Uri.parse('https://generativelanguage.googleapis.com/v1beta/');

  /// Modèle stable proposé sur l'offre gratuite (décembre 2026).
  static const defaultModel = 'gemini-3.6-flash';

  final String _apiKey;
  final String model;
  final http.Client _http;
  final Uri _base;

  @override
  String get label => 'Gemini · $model';

  @override
  AiProvider get provider => AiProvider.gemini;

  @override
  Future<String> complete({
    required String system,
    required String user,
    required Map<String, Object?> schema,
  }) async {
    final response = await postJson(
      _http,
      _base.resolve('models/${Uri.encodeComponent(model)}:generateContent'),
      headers: {'x-goog-api-key': _apiKey},
      body: {
        'systemInstruction': {
          'parts': [
            {'text': system},
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': user},
            ],
          },
        ],
        'generationConfig': {
          'responseMimeType': 'application/json',
          'responseJsonSchema': schema,
        },
      },
    );
    final body = jsonBody(response);
    if (response.statusCode != 200) throw _error(response, body);

    final feedback = body?['promptFeedback'];
    if (feedback is Map<String, Object?> && feedback['blockReason'] != null) {
      throw const AiProviderException(
        AiFailure.blocked,
        'Demande bloquée par le fournisseur.',
      );
    }
    final candidates = body?['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const AiProviderException(AiFailure.provider, 'Réponse vide.');
    }
    final candidate = candidates.first as Map<String, Object?>;
    switch (candidate['finishReason']) {
      case 'MAX_TOKENS':
        throw const AiProviderException(
          AiFailure.truncated,
          'Réponse coupée : demande moins de créneaux à la fois.',
        );
      case 'SAFETY' || 'PROHIBITED_CONTENT' || 'BLOCKLIST':
        throw const AiProviderException(
          AiFailure.blocked,
          'Réponse bloquée par le fournisseur.',
        );
    }
    final parts = (candidate['content'] as Map<String, Object?>?)?['parts'];
    final text = [
      if (parts is List)
        for (final p in parts)
          if (p is Map<String, Object?> && p['text'] is String) p['text'],
    ].join();
    if (text.trim().isEmpty) {
      throw const AiProviderException(AiFailure.provider, 'Réponse vide.');
    }
    return text;
  }

  static AiProviderException _error(
    http.Response response,
    Map<String, Object?>? body,
  ) {
    final error = body?['error'];
    final status = error is Map<String, Object?> ? '${error['status']}' : '';
    final message = error is Map<String, Object?> && error['message'] is String
        ? error['message']! as String
        : 'HTTP ${response.statusCode}';
    final invalidKey =
        response.statusCode == 401 ||
        response.statusCode == 403 ||
        (response.statusCode == 400 && message.contains('API key'));
    if (invalidKey) return AiProviderException(AiFailure.invalidKey, message);
    if (response.statusCode == 429 || status == 'RESOURCE_EXHAUSTED') {
      return AiProviderException(
        AiFailure.rateLimited,
        message,
        retryAfter: retryAfterOf(response),
      );
    }
    return AiProviderException(AiFailure.provider, message);
  }
}
