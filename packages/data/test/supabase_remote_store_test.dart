import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makros_data/makros_data.dart';
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

void main() {
  final requests = <http.Request>[];
  late List<List<Map<String, Object?>>> pages;

  SupabaseRemoteStore store({int pageSize = 2}) {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET') {
          final body = pages.isEmpty ? const [] : pages.removeAt(0);
          return http.Response(
            jsonEncode(body),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return http.Response('', 201, request: request);
      }),
    );
    return SupabaseRemoteStore(client, {
      'meals': ['id'],
      'daily_validations': ['user_id', 'date'],
    }, pageSize: pageSize);
  }

  setUp(() {
    requests.clear();
    pages = [];
  });

  test('upsert : conflit sur la clé primaire, par lots', () async {
    await store().upsert('daily_validations', [
      for (var i = 0; i < 3; i++) {'user_id': 'u', 'date': '2026-12-0${i + 1}'},
    ]);
    expect(requests, hasLength(2)); // lots de 2 puis 1
    final first = requests.first;
    expect(first.method, 'POST');
    expect(first.url.path, '/rest/v1/daily_validations');
    expect(first.url.queryParameters['on_conflict'], 'user_id,date');
    expect(first.headers['Prefer'], contains('resolution=merge-duplicates'));
    expect(jsonDecode(first.body), hasLength(2));
  });

  test('changesSince : curseur, tri croissant, pagination', () async {
    pages = [
      [
        {'id': 'a', 'server_updated_at': '2026-12-02T10:00:00+00:00'},
        {'id': 'b', 'server_updated_at': '2026-12-02T10:00:01+00:00'},
      ],
      [
        {'id': 'c', 'server_updated_at': '2026-12-02T10:00:02+00:00'},
      ],
    ];
    final rows = await store().changesSince(
      'meals',
      DateTime.utc(2026, 12, 2, 9),
    );
    expect(rows.map((r) => r['id']), ['a', 'b', 'c']);
    expect(requests, hasLength(2));
    final query = requests.first.url.queryParameters;
    expect(query['server_updated_at'], 'gt.2026-12-02T09:00:00.000Z');
    expect(query['order'], startsWith('server_updated_at.asc'));
    expect(query['offset'], '0');
    expect(query['limit'], '2');
    expect(requests.last.url.queryParameters['offset'], '2');
  });

  test(
    'changesSince : départage par clé primaire (lignes de même heure)',
    () async {
      pages = [[]];
      await store().changesSince('daily_validations', null);
      expect(
        requests.single.url.queryParameters['order'],
        'server_updated_at.asc.nullslast,user_id.asc.nullslast,'
        'date.asc.nullslast',
      );
    },
  );

  test('changesSince sans curseur : pas de filtre', () async {
    pages = [[]];
    expect(await store().changesSince('meals', null), isEmpty);
    expect(
      requests.single.url.queryParameters.containsKey('server_updated_at'),
      isFalse,
    );
  });

  test('table inconnue refusée', () async {
    await expectLater(
      store().upsert('inconnue', const []),
      throwsArgumentError,
    );
  });

  test('suppression du compte : RPC delete_my_account', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response('', 204, request: request);
      }),
    );
    await SupabaseAccountRemote(client).deleteAccount();
    final rpc = requests.single;
    expect(rpc.method, 'POST');
    expect(rpc.url.path, '/rest/v1/rpc/delete_my_account');
  });
}
