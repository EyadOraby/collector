import 'dart:convert';

import 'package:collector/data/numista.dart';
import 'package:collector/data/store.dart';
import 'package:collector/models/entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _reply(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, Object?> _type(
  int id,
  String title, {
  String category = 'coin',
  int? from,
  int? to,
}) => {
  'id': id,
  'title': title,
  'category': category,
  'issuer': {'code': 'egypt', 'name': 'Egypt'},
  'min_year': ?from,
  'max_year': ?to,
  'obverse_thumbnail': 'https://en.numista.com/catalogue/photos/egypt/$id.jpg',
};

/// A trimmed reply from GET /v3/types/{id}, in the documented shape.
const _details = {
  'id': 6286,
  'url': 'https://en.numista.com/catalogue/pieces6286.html',
  'title': '1 Pound - Tutankhamun',
  'category': 'coin',
  'issuer': {'code': 'egypt', 'name': 'Egypt'},
  'min_year': 2005,
  'max_year': 2023,
  'value': {
    'text': '1 Pound',
    'numeric_value': 1,
    'currency': {'id': 1, 'name': 'Pound', 'full_name': 'Pound (1834-date)'},
  },
  'composition': {'text': 'Bimetallic: brass plated steel centre'},
  'weight': 8.5,
  'size': 25,
  'obverse': {
    'description': 'Value',
    'picture': 'https://en.numista.com/catalogue/photos/egypt/1-original.jpg',
    'thumbnail': 'https://en.numista.com/catalogue/photos/egypt/1-180.jpg',
    'picture_copyright': 'Someone',
  },
  'reverse': {'description': 'Tutankhamun'},
  'references': [
    {
      'catalogue': {'id': 3, 'code': 'KM'},
      'number': '940',
    },
  ],
};

void main() {
  test('a search sends the key header and asks for the best matches', () async {
    late http.Request sent;
    final client = NumistaClient(
      client: MockClient((req) async {
        sent = req;
        return _reply({
          'count': 1,
          'types': [_type(6286, '1 Pound - Tutankhamun', from: 2005, to: 2023)],
        });
      }),
    );
    final found = await client.search('1 pound Egypt', apiKey: 'numista-key');

    expect(sent.method, 'GET');
    expect(sent.url.host, 'api.numista.com');
    expect(sent.url.path, '/v3/types');
    expect(sent.url.queryParameters['q'], '1 pound Egypt');
    expect(sent.url.queryParameters['order'], 'relevance');
    expect(sent.url.queryParameters['lang'], 'en');
    expect(sent.headers['Numista-API-Key'], 'numista-key');

    final m = found.single;
    expect(m.id, 6286);
    expect(m.title, '1 Pound - Tutankhamun');
    expect(m.issuer, 'Egypt');
    expect(m.years, '2005–2023');
    expect(m.thumbnail, startsWith('https://en.numista.com/'));
  });

  test('matches of the right kind and year come first', () async {
    final client = NumistaClient(
      client: MockClient(
        (_) async => _reply({
          'count': 4,
          'types': [
            _type(1, '1 Pound (note)', category: 'banknote', from: 1967),
            _type(2, '1 Pound - old', from: 1940, to: 1950),
            _type(3, '1 Pound - new', from: 2005, to: 2023),
            {'id': 4},
          ],
        }),
      ),
    );
    final found = await client.search(
      '1 pound',
      apiKey: 'k',
      kind: 'coin',
      year: 2019,
    );
    expect(found.map((m) => m.id), [3, 2, 1], reason: 'untitled 4 dropped');
  });

  test('an empty search sends nothing', () async {
    var calls = 0;
    final client = NumistaClient(
      client: MockClient((_) async {
        calls++;
        return _reply({'types': <Object>[]});
      }),
    );
    expect(await client.search('  ', apiKey: 'k'), isEmpty);
    expect(calls, 0);
  });

  test('details are read into what the app keeps', () async {
    late Uri asked;
    final client = NumistaClient(
      client: MockClient((req) async {
        asked = req.url;
        return _reply(_details);
      }),
    );
    final d = await client.details(6286, apiKey: 'k');

    expect(asked.path, '/v3/types/6286');
    expect(d.title, '1 Pound - Tutankhamun');
    expect(d.url, 'https://en.numista.com/catalogue/pieces6286.html');
    expect(d.issuer, 'Egypt');
    expect(d.years, '2005–2023');
    expect(d.value, '1 Pound');
    expect(d.composition, startsWith('Bimetallic'));
    expect(d.weight, 8.5);
    expect(d.size, 25);
    expect(d.references, ['KM# 940']);
    expect(d.obverse!.thumbnail, endsWith('1-180.jpg'));
    expect(d.obverse!.copyright, 'Someone');
    expect(d.reverse, isNull, reason: 'no picture for that side');
  });

  test('linked details survive a save and reload', () async {
    final details = NumistaDetails.fromApi(_details);
    final storage = MemoryStorage();
    final store = CollectionStore(storage);
    await store.save(
      Entry(
        id: 'a',
        kind: 'coin',
        country: 'Egypt',
        denomination: '1 pound',
        numista: details,
        addedAt: DateTime(2026, 12, 1),
      ),
    );
    final again = CollectionStore(storage).byId('a')!.numista!;
    expect(again.toJson(), details.toJson());

    await store.save(store.byId('a')!.copyWith(unlinkNumista: true));
    expect(CollectionStore(storage).byId('a')!.numista, isNull);
  });

  test('a link that is not https falls back to the Numista page', () {
    final d = NumistaDetails.fromJson({
      'id': 7,
      'title': 'x',
      'url': 'javascript:alert(1)',
    })!;
    expect(d.url, 'https://en.numista.com/catalogue/pieces7.html');
    expect(NumistaDetails.fromJson({'title': 'no id'}), isNull);
  });

  for (final (status, words) in [
    (401, 'Settings'),
    (429, 'quota'),
    (500, '500'),
  ]) {
    test('a $status reply gives a clear message', () async {
      final client = NumistaClient(
        client: MockClient(
          (_) async => _reply({'error_message': 'nope'}, status),
        ),
      );
      expect(
        () => client.search('x', apiKey: 'k'),
        throwsA(
          isA<NumistaException>().having(
            (e) => e.message,
            'message',
            contains(words),
          ),
        ),
      );
    });
  }

  test('a network failure is reported', () async {
    final client = NumistaClient(
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    expect(
      () => client.details(1, apiKey: 'k'),
      throwsA(isA<NumistaException>()),
    );
  });

  test('a reply that never comes is reported', () async {
    final client = NumistaClient(
      client: MockClient(
        (_) => Future.delayed(const Duration(seconds: 5), () => _reply({})),
      ),
      timeout: const Duration(milliseconds: 50),
    );
    expect(
      () => client.search('x', apiKey: 'k'),
      throwsA(
        isA<NumistaException>().having(
          (e) => e.message,
          'message',
          contains('Could not reach'),
        ),
      ),
    );
  });

  test('the search text comes from the denomination and country', () {
    expect(
      NumistaClient.queryFor(denomination: ' 1 pound ', country: 'Egypt'),
      '1 pound Egypt',
    );
    expect(NumistaClient.queryFor(denomination: '', country: 'Egypt'), 'Egypt');
  });
}
