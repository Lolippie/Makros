import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Client d'IA générative (« apporte ta propre clé »). L'appel part
/// directement du téléphone vers le fournisseur : aucun serveur Makros.
///
/// La clé n'est jamais journalisée ni incluse dans les messages d'erreur.
/// Fournisseur d'IA : l'accord sur l'envoi des données est demandé pour
/// chacun.
enum AiProvider { gemini, openRouter }

abstract interface class MealAiClient {
  /// Fournisseur appelé.
  AiProvider get provider;

  /// Nom du fournisseur et du modèle, pour l'affichage.
  String get label;

  /// Envoie le prompt et renvoie le texte de la réponse (JSON attendu).
  Future<String> complete({
    required String system,
    required String user,
    required Map<String, Object?> schema,
  });
}

enum AiFailure {
  /// Clé absente, invalide ou révoquée : à reconnecter.
  invalidKey,

  /// Crédits ou budget épuisés.
  quotaExceeded,

  /// Trop de requêtes : réessayer plus tard ([AiProviderException.retryAfter]).
  rateLimited,

  /// Réponse bloquée par les filtres du fournisseur.
  blocked,

  /// Réponse coupée (limite de longueur) : JSON probablement incomplet.
  truncated,

  /// Pas de réseau ou délai dépassé.
  network,

  /// Autre erreur du fournisseur.
  provider,
}

class AiProviderException implements Exception {
  const AiProviderException(this.failure, this.message, {this.retryAfter});

  final AiFailure failure;
  final String message;
  final Duration? retryAfter;

  @override
  String toString() => 'Erreur IA (${failure.name}) : $message';
}

/// Délai d'attente par défaut d'une génération.
const aiRequestTimeout = Duration(seconds: 90);

/// POST JSON commun aux clients, avec erreurs réseau normalisées.
Future<http.Response> postJson(
  http.Client client,
  Uri url, {
  required Map<String, String> headers,
  required Object body,
  Duration timeout = aiRequestTimeout,
}) async {
  try {
    return await client
        .post(
          url,
          headers: {'Content-Type': 'application/json', ...headers},
          body: jsonEncode(body),
        )
        .timeout(timeout);
  } on TimeoutException {
    throw const AiProviderException(AiFailure.network, 'Délai dépassé.');
  } on http.ClientException {
    // Inclut les erreurs de socket, que le client http enveloppe : pas de
    // dart:io ici, pour que le paquet compile aussi sur le Web.
    throw const AiProviderException(AiFailure.network, 'Pas de connexion.');
  }
}

/// Corps JSON d'une réponse, ou null s'il n'est pas lisible.
Map<String, Object?>? jsonBody(http.Response response) {
  try {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// En-tête `Retry-After` en secondes, s'il est présent.
Duration? retryAfterOf(http.Response response) {
  final seconds = int.tryParse(response.headers['retry-after'] ?? '');
  return seconds == null ? null : Duration(seconds: seconds);
}
