import 'dart:convert';

import 'package:collector/data/identifier.dart';
import 'package:collector/data/numista.dart';
import 'package:collector/data/store.dart';
import 'package:collector/main.dart';
import 'package:collector/ui/editor_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('an empty collection invites the first scan', (tester) async {
    await tester.pumpWidget(
      CollectorApp(store: CollectionStore(MemoryStorage())),
    );
    expect(find.text('Start the collection'), findsOneWidget);
    expect(find.text('Scan a piece'), findsOneWidget);
  });

  testWidgets('a scanned photo is identified, noted and saved', (tester) async {
    // A tall screen, so the whole form is built.
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = CollectionStore(MemoryStorage());
    await store.setApiKey('k');
    final reply = {
      'is_currency': true,
      'kind': 'banknote',
      'country': 'Spain',
      'denomination': '100 pesetas',
      'currency': 'Spanish peseta',
      'year': '1953',
      'material': 'Paper',
      'description': 'A portrait and a city view.',
      'confidence': 'medium',
    };
    final identifier = Identifier(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'stop_reason': 'end_turn',
            'content': [
              {'type': 'text', 'text': jsonEncode(reply)},
            ],
          }),
          200,
        ),
      ),
    );
    final photo = img.encodeJpg(img.Image(width: 40, height: 25));
    await tester.pumpWidget(CollectorApp(store: store, identifier: identifier));
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => EditorPage(photo: photo)));
    await tester.pumpAndSettle();

    expect(find.text('100 pesetas'), findsOneWidget);
    expect(find.textContaining('medium confidence'), findsOneWidget);
    final notes = find.widgetWithText(TextField, 'My notes');
    await tester.enterText(notes, 'Bought in Madrid');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(store.entries.single.denomination, '100 pesetas');
    expect(store.entries.single.notes, 'Bought in Madrid');
    expect(find.text('100 pesetas · Spain'), findsOneWidget);
  });

  testWidgets('an identified piece is linked to its Numista entry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = CollectionStore(MemoryStorage());
    await store.setApiKey('k');
    await store.setNumistaKey('nk');
    final identifier = Identifier(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'stop_reason': 'end_turn',
            'content': [
              {
                'type': 'text',
                'text': jsonEncode({
                  'is_currency': true,
                  'kind': 'coin',
                  'country': 'Egypt',
                  'denomination': '1 pound',
                  'currency': 'Egyptian pound',
                  'year': '2019',
                  'material': '',
                  'description': 'Tutankhamun.',
                  'confidence': 'high',
                }),
              },
            ],
          }),
          200,
        ),
      ),
    );
    final asked = <Uri>[];
    final numista = NumistaClient(
      client: MockClient((req) async {
        asked.add(req.url);
        expect(req.headers['Numista-API-Key'], 'nk');
        if (req.url.path == '/v3/types') {
          return http.Response(
            jsonEncode({
              'count': 2,
              'types': [
                {'id': 11, 'title': '1 Pound - Cleopatra', 'min_year': 1990},
                {
                  'id': 6286,
                  'title': '1 Pound - Tutankhamun',
                  'issuer': {'code': 'egypt', 'name': 'Egypt'},
                  'min_year': 2005,
                  'max_year': 2023,
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'id': 6286,
            'url': 'https://en.numista.com/catalogue/pieces6286.html',
            'title': '1 Pound - Tutankhamun',
            'issuer': {'code': 'egypt', 'name': 'Egypt'},
            'min_year': 2005,
            'max_year': 2023,
            'composition': {'text': 'Bimetallic'},
            'references': [
              {
                'catalogue': {'id': 3, 'code': 'KM'},
                'number': '940',
              },
            ],
          }),
          200,
        );
      }),
    );
    final photo = img.encodeJpg(img.Image(width: 40, height: 40));
    await tester.pumpWidget(
      CollectorApp(store: store, identifier: identifier, numista: numista),
    );
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => EditorPage(photo: photo)));
    await tester.pumpAndSettle();

    // Searched straight after identification, the 2019 type first.
    expect(asked.single.queryParameters['q'], '1 pound Egypt');
    final tiles = find.byType(ListTile);
    expect(
      tester.widget<Text>(
        find.descendant(of: tiles.first, matching: find.byType(Text)).first,
      ),
      isA<Text>().having((t) => t.data, 'data', '1 Pound - Tutankhamun'),
    );

    await tester.tap(find.text('1 Pound - Tutankhamun'));
    await tester.pumpAndSettle();
    expect(asked.last.path, '/v3/types/6286');
    expect(find.text('Numista catalogue'), findsOneWidget);
    expect(find.text('N# 6286, KM# 940'), findsOneWidget);
    // Empty fields are filled in from the catalogue.
    expect(find.widgetWithText(TextField, 'Bimetallic'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = store.entries.single;
    expect(saved.numista!.id, 6286);
    expect(saved.material, 'Bimetallic');
    expect(saved.year, '2019', reason: 'what Claude read is kept');
  });

  testWidgets('without a Numista key the editor looks as before', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = CollectionStore(MemoryStorage());
    await tester.pumpWidget(CollectorApp(store: store));
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => const EditorPage()));
    await tester.pumpAndSettle();
    expect(find.text('Find it in Numista'), findsNothing);
    expect(find.text('Numista catalogue'), findsNothing);
  });
}
