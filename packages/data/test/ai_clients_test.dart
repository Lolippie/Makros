import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makros_data/makros_data.dart';
import 'package:test/test.dart';

const _schema = <String, Object?>{'type': 'object'};
const _key = 'sk-secret-123';

http.Response _json(
  Object body,
  http.Request request, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response(
  jsonEncode(body),
  status,
  request: request,
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);

Future<String> _complete(MealAiClient client) =>
    client.complete(system: 'sys', user: 'usr', schema: _schema);

Matcher _fails(AiFailure failure) => throwsA(
  isA<AiProviderException>()
      .having((e) => e.failure, 'failure', failure)
      .having((e) => e.toString(), 'toString', isNot(contains(_key))),
);

void main() {
  group('OpenRouterClient', () {
    test('envoie le schéma strict et renvoie le contenu', () async {
      late http.Request sent;
      final client = OpenRouterClient(
        apiKey: _key,
        model: 'meta/llama:free',
        httpClient: MockClient((request) async {
          sent = request;
          return _json({
            'choices': [
              {
                'finish_reason': 'stop',
                'message': {'content': '{"meals":[]}'},
              },
            ],
          }, request);
        }),
      );

      expect(await _complete(client), '{"meals":[]}');
      expect(
        sent.url.toString(),
        'https://openrouter.ai/api/v1/chat/completions',
      );
      expect(sent.headers['Authorization'], 'Bearer $_key');
      final body = jsonDecode(sent.body) as Map<String, Object?>;
      expect(body['model'], 'meta/llama:free');
      final format = body['response_format']! as Map<String, Object?>;
      expect(format['type'], 'json_schema');
      expect(format['json_schema'], {
        'name': 'meal_plan',
        'strict': true,
        'schema': _schema,
      });
      expect((body['messages']! as List).length, 2);
    });

    test('traduit les codes HTTP en erreurs typées', () async {
      Future<void> check(int status, AiFailure failure) {
        final client = OpenRouterClient(
          apiKey: _key,
          model: 'm',
          httpClient: MockClient(
            (request) async => _json(
              {
                'error': {'code': status, 'message': 'nope'},
              },
              request,
              status: status,
              headers: {'retry-after': '30'},
            ),
          ),
        );
        return expectLater(_complete(client), _fails(failure));
      }

      await check(401, AiFailure.invalidKey);
      await check(402, AiFailure.quotaExceeded);
      await check(403, AiFailure.quotaExceeded);
      await check(429, AiFailure.rateLimited);
      await check(500, AiFailure.provider);
    });

    test('429 transmet le délai Retry-After', () async {
      final client = OpenRouterClient(
        apiKey: _key,
        model: 'm',
        httpClient: MockClient(
          (request) async =>
              _json({}, request, status: 429, headers: {'retry-after': '30'}),
        ),
      );
      await expectLater(
        _complete(client),
        throwsA(
          isA<AiProviderException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 30),
          ),
        ),
      );
    });

    test('réponse coupée ou filtrée', () async {
      Future<void> check(String reason, AiFailure failure) {
        final client = OpenRouterClient(
          apiKey: _key,
          model: 'm',
          httpClient: MockClient(
            (request) async => _json({
              'choices': [
                {
                  'finish_reason': reason,
                  'message': {'content': '{"mea'},
                },
              ],
            }, request),
          ),
        );
        return expectLater(_complete(client), _fails(failure));
      }

      await check('length', AiFailure.truncated);
      await check('content_filter', AiFailure.blocked);
    });

    test('erreur réseau', () async {
      final client = OpenRouterClient(
        apiKey: _key,
        model: 'm',
        httpClient: MockClient(
          (request) async => throw http.ClientException('down'),
        ),
      );
      await expectLater(_complete(client), _fails(AiFailure.network));
    });

    test('keyInfo lit la consommation', () async {
      final client = OpenRouterClient(
        apiKey: _key,
        model: 'm',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/api/v1/key');
          return _json({
            'data': {
              'usage': 0.5,
              'limit': null,
              'limit_remaining': null,
              'is_free_tier': true,
              'free_model_daily_requests': {
                'used': 12,
                'limit': 50,
                'remaining': 38,
              },
            },
          }, request);
        }),
      );
      final info = await client.keyInfo();
      expect(info.usage, 0.5);
      expect(info.limit, isNull);
      expect(info.isFreeTier, isTrue);
      expect(info.freeRequestsRemaining, 38);
      expect(info.freeRequestsLimit, 50);
    });
  });

  group('OpenRouterOAuth', () {
    test('défi S256 conforme à la RFC 7636', () {
      // Exemple de l'annexe B de la RFC 7636.
      expect(
        OpenRouterOAuth.challengeOf(
          'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk',
        ),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
      );
    });

    test('vérificateur base64url sans remplissage', () {
      final pkce = OpenRouterOAuth.createPkce(Random(1));
      expect(pkce.verifier, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
      expect(pkce.challenge, OpenRouterOAuth.challengeOf(pkce.verifier));
    });

    test('state aléatoire, base64url', () {
      final a = OpenRouterOAuth.createState();
      expect(a, matches(RegExp(r'^[A-Za-z0-9_-]{22}$')));
      expect(OpenRouterOAuth.createState(), isNot(a));
    });

    test('URL d\'autorisation', () {
      final url = OpenRouterOAuth().authorizationUrl(
        callbackUrl: Uri.parse('makros://openrouter'),
        challenge: 'abc',
        state: 'xyz',
      );
      expect(url.host, 'openrouter.ai');
      expect(url.path, '/auth');
      expect(url.queryParameters, {
        'callback_url': 'makros://openrouter',
        'code_challenge': 'abc',
        'code_challenge_method': 'S256',
        'state': 'xyz',
        'key_label': 'Makros',
      });
    });

    test('échange du code contre une clé', () async {
      final oauth = OpenRouterOAuth(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/api/v1/auth/keys');
          expect(jsonDecode(request.body), {
            'code': 'c0de',
            'code_verifier': 'v',
            'code_challenge_method': 'S256',
          });
          return _json({'key': 'sk-or-new'}, request);
        }),
      );
      expect(
        await oauth.exchangeCode(code: 'c0de', verifier: 'v'),
        'sk-or-new',
      );
    });

    test('code refusé', () async {
      final oauth = OpenRouterOAuth(
        httpClient: MockClient(
          (request) async => _json({}, request, status: 403),
        ),
      );
      await expectLater(
        oauth.exchangeCode(code: 'c', verifier: 'v'),
        _fails(AiFailure.invalidKey),
      );
    });
  });

  group('GeminiClient', () {
    test('envoie la consigne système et le schéma JSON', () async {
      late http.Request sent;
      final client = GeminiClient(
        apiKey: _key,
        httpClient: MockClient((request) async {
          sent = request;
          return _json({
            'candidates': [
              {
                'finishReason': 'STOP',
                'content': {
                  'parts': [
                    {'text': '{"meals":'},
                    {'text': '[]}'},
                  ],
                },
              },
            ],
          }, request);
        }),
      );

      expect(await _complete(client), '{"meals":[]}');
      expect(
        sent.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/'
        '${GeminiClient.defaultModel}:generateContent',
      );
      expect(sent.headers['x-goog-api-key'], _key);
      expect(sent.url.queryParameters, isEmpty, reason: 'clé hors de l\'URL');
      final body = jsonDecode(sent.body) as Map<String, Object?>;
      expect(body['systemInstruction'], {
        'parts': [
          {'text': 'sys'},
        ],
      });
      expect(body['generationConfig'], {
        'responseMimeType': 'application/json',
        'responseJsonSchema': _schema,
      });
    });

    test('erreurs typées', () async {
      Future<void> check(int status, Object body, AiFailure failure) {
        final client = GeminiClient(
          apiKey: _key,
          httpClient: MockClient(
            (request) async => _json(body, request, status: status),
          ),
        );
        return expectLater(_complete(client), _fails(failure));
      }

      await check(400, {
        'error': {
          'message': 'API key not valid.',
          'status': 'INVALID_ARGUMENT',
        },
      }, AiFailure.invalidKey);
      await check(429, {
        'error': {'message': 'Quota', 'status': 'RESOURCE_EXHAUSTED'},
      }, AiFailure.rateLimited);
      await check(200, {
        'promptFeedback': {'blockReason': 'SAFETY'},
      }, AiFailure.blocked);
      await check(200, {
        'candidates': [
          {
            'finishReason': 'MAX_TOKENS',
            'content': {'parts': []},
          },
        ],
      }, AiFailure.truncated);
      await check(200, {'candidates': []}, AiFailure.provider);
    });
  });
}
