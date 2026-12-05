import 'dart:convert';

import 'package:collector/data/numista.dart';
import 'package:collector/data/store.dart';
import 'package:collector/models/entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Entry _entry(String id, String kind, String country, int day) => Entry(
  id: id,
  kind: kind,
  country: country,
  denomination: '1',
  addedAt: DateTime(2026, 11, day),
);

void main() {
  test('entries survive a reload, newest first', () async {
    final storage = MemoryStorage();
    final store = CollectionStore(storage);
    await store.save(_entry('a', 'coin', 'Egypt', 1));
    await store.save(_entry('b', 'banknote', 'Spain', 2));
    await store.save(_entry('c', 'coin', 'egypt', 3));

    final again = CollectionStore(storage);
    expect(again.entries.map((e) => e.id), ['c', 'b', 'a']);
    expect(again.coins, 2);
    expect(again.banknotes, 1);
    expect(again.countries, 2);
  });

  test('editing keeps one entry and delete removes the photo', () async {
    final store = CollectionStore(MemoryStorage());
    final photo = img.encodeJpg(img.Image(width: 10, height: 10));
    await store.save(_entry('a', 'coin', 'Egypt', 1), photo: photo);
    await store.save(store.byId('a')!.copyWith(notes: 'From my grandfather'));
    expect(store.entries, hasLength(1));
    expect(store.byId('a')!.notes, 'From my grandfather');
    expect(store.photo('a'), isNotNull);

    await store.delete('a');
    expect(store.entries, isEmpty);
    expect(store.photo('a'), isNull);
  });

  test('export carries every entry with a small JPEG thumbnail', () async {
    final store = CollectionStore(MemoryStorage());
    final big = img.encodeJpg(img.Image(width: 800, height: 600));
    await store.save(_entry('a', 'coin', 'Egypt', 1), photo: big);
    await store.save(_entry('b', 'banknote', 'Spain', 2));

    final json = jsonDecode(store.exportBackup()) as Map<String, Object?>;
    final entries = (json['entries']! as List).cast<Map<String, Object?>>();
    expect(entries, hasLength(2));
    final thumb = entries.firstWhere((e) => e['id'] == 'a')['thumb']! as String;
    expect(thumb, startsWith('data:image/jpeg;base64,'));
    final decoded = img.decodeJpg(base64Decode(thumb.split(',').last))!;
    expect(decoded.width, 320);
    expect(
      entries.firstWhere((e) => e['id'] == 'b').containsKey('thumb'),
      isFalse,
    );
  });

  test('the API key is stored trimmed and can be removed', () async {
    final store = CollectionStore(MemoryStorage());
    expect(store.apiKey, isNull);
    await store.setApiKey('  key  ');
    expect(store.apiKey, 'key');
    await store.setApiKey(null);
    expect(store.apiKey, isNull);
  });

  group('public gallery export', () {
    const numista = NumistaDetails(
      id: 6286,
      title: '1 Pound - Tutankhamun',
      url: 'https://en.numista.com/catalogue/pieces6286.html',
      minYear: 2005,
      maxYear: 2023,
      composition: 'Bimetallic',
      references: ['KM# 940'],
      obverse: NumistaImage(
        picture: 'https://en.numista.com/catalogue/photos/egypt/1.jpg',
        copyright: 'Someone',
      ),
    );

    Future<CollectionStore> filled() async {
      final store = CollectionStore(MemoryStorage());
      await store.setApiKey('sk-ant-secret');
      await store.setNumistaKey('numista-secret');
      await store.save(
        Entry(
          id: 'a',
          kind: 'coin',
          country: 'Egypt',
          denomination: '1 pound',
          currency: 'Egyptian pound',
          year: '2019',
          material: 'Bimetallic',
          description: 'Tutankhamun',
          notes: 'From my grandfather, private',
          confidence: 'high',
          numista: numista,
          addedAt: DateTime(2026, 11, 1),
        ),
        photo: img.encodeJpg(img.Image(width: 800, height: 600)),
      );
      return store;
    }

    Map<String, Object?> only(String json) =>
        ((jsonDecode(json) as Map)['entries'] as List).single
            as Map<String, Object?>;

    test('never carries notes, keys, confidence or Numista pictures', () async {
      final store = await filled();
      final text = store.exportPublic(PublicField.values.toSet());
      for (final secret in [
        'grandfather',
        'sk-ant-secret',
        'numista-secret',
        'Someone',
        'photos/egypt',
      ]) {
        expect(text, isNot(contains(secret)), reason: secret);
      }
      final e = only(text);
      expect(e.containsKey('notes'), isFalse);
      expect(e.containsKey('confidence'), isFalse);
      expect(e['year'], '2019');
      expect(e['era'], '2000 onward');
      expect(e['currency'], 'Egyptian pound');
      expect(e['material'], 'Bimetallic');
      expect(e['description'], 'Tutankhamun');
      expect(e['thumb'], startsWith('data:image/jpeg;base64,'));
      expect(e['numista'], {
        'id': 6286,
        'title': '1 Pound - Tutankhamun',
        'url': 'https://en.numista.com/catalogue/pieces6286.html',
        'reference': 'KM# 940',
      });
    });

    test('carries only the fields the owner chose', () async {
      final store = await filled();
      final e = only(store.exportPublic({}));
      expect(e.keys.toSet(), {'id', 'kind', 'country', 'denomination'});
      expect(e['country'], 'Egypt');

      final some = only(
        store.exportPublic({PublicField.year, PublicField.numista}),
      );
      expect(some.keys.toSet(), {
        'id',
        'kind',
        'country',
        'denomination',
        'year',
        'era',
        'numista',
      });
    });

    test('the choice of fields is kept, all of them by default', () async {
      final storage = MemoryStorage();
      final store = CollectionStore(storage);
      expect(store.publicFields, PublicField.values.toSet());
      await store.setPublicFields({PublicField.photo, PublicField.year});
      expect(CollectionStore(storage).publicFields, {
        PublicField.photo,
        PublicField.year,
      });
      await store.setPublicFields({});
      expect(CollectionStore(storage).publicFields, isEmpty);
    });

    test('the backup keeps notes and Numista details, but no keys', () async {
      final store = await filled();
      final text = store.exportBackup();
      expect(text, contains('From my grandfather'));
      expect(text, contains('KM# 940'));
      expect(text, isNot(contains('sk-ant-secret')));
      expect(text, isNot(contains('numista-secret')));

      final copy = CollectionStore(MemoryStorage());
      await copy.importJson(text);
      expect(copy.byId('a')!.notes, 'From my grandfather, private');
      expect(copy.byId('a')!.numista!.references, ['KM# 940']);
    });
  });

  test('the Numista key is stored trimmed and can be removed', () async {
    final store = CollectionStore(MemoryStorage());
    expect(store.numistaKey, isNull);
    await store.setNumistaKey('  nk  ');
    expect(store.numistaKey, 'nk');
    await store.setNumistaKey(null);
    expect(store.numistaKey, isNull);
  });
}
