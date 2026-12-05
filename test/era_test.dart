import 'package:collector/data/era.dart';
import 'package:collector/data/numista.dart';
import 'package:collector/data/store.dart';
import 'package:collector/models/entry.dart';
import 'package:flutter_test/flutter_test.dart';

Entry _entry(
  String id, {
  String year = '',
  String country = 'Egypt',
  int day = 1,
  NumistaDetails? numista,
}) => Entry(
  id: id,
  kind: 'coin',
  country: country,
  denomination: '1',
  year: year,
  numista: numista,
  addedAt: DateTime(2026, 11, day),
);

void main() {
  test('reads the year from the ways a year or era is written', () {
    final cases = {
      '1953': 1953,
      'c. 1900': 1900,
      '1950s': 1950,
      '1901–1910': 1901,
      '19th century': 1800,
      'early 20th-century': 1900,
      '1st century BC': -100,
      '44 BC': -44,
      'Ptolemaic, 305–30 BC': -305,
      'AD 79': 79,
      '1293 AH': 1876,
      'AH 1293 (1876)': 1876,
      'Mohammad Reza Shah 1958': 1958,
      '': null,
      'Roman': null,
      'grade 12': null,
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      expect(yearOf(key), value, reason: key);
    }
  });

  test('places pieces in eras, from words when there is no year', () {
    expect(eraOf(_entry('a', year: '1953')), Era.lateTwentieth);
    expect(eraOf(_entry('a', year: '1949')), Era.earlyTwentieth);
    expect(eraOf(_entry('a', year: '2019')), Era.recent);
    expect(eraOf(_entry('a', year: '1876')), Era.nineteenth);
    expect(eraOf(_entry('a', year: '1650')), Era.earlyModern);
    expect(eraOf(_entry('a', year: 'Mamluk')), Era.medieval);
    expect(eraOf(_entry('a', year: 'Roman Empire')), Era.ancient);
    expect(eraOf(_entry('a', year: '300 BC')), Era.ancient);
    expect(eraOf(_entry('a')), Era.unknown);
  });

  test('a linked Numista entry dates a piece with no year', () {
    const n = NumistaDetails(
      id: 1,
      title: 't',
      url: 'https://x',
      minYear: 1925,
    );
    expect(eraOf(_entry('a', numista: n)), Era.earlyTwentieth);
    expect(sortYear(_entry('a', numista: n)), 1925);
    expect(sortYear(_entry('a', year: '2001', numista: n)), 2001);
  });

  test('sorts by age with unknown years last, either way', () {
    final list = [
      _entry('new', year: '2019'),
      _entry('none'),
      _entry('old', year: '1876'),
      _entry('roman', year: 'Roman'),
      _entry('mid', year: '1953'),
    ];
    expect(sortEntries(list, SortOrder.oldest).map((e) => e.id), [
      'roman',
      'old',
      'mid',
      'new',
      'none',
    ]);
    expect(sortEntries(list, SortOrder.newest).map((e) => e.id), [
      'new',
      'mid',
      'old',
      'roman',
      'none',
    ]);
  });

  test('sorts by country and by when pieces were added', () {
    final list = [
      _entry('b', country: 'spain', day: 1),
      _entry('c', country: '', day: 2),
      _entry('a', country: 'Egypt', day: 3),
      _entry('d', country: 'Egypt', day: 4),
    ];
    expect(sortEntries(list, SortOrder.country).map((e) => e.id), [
      'd',
      'a',
      'b',
      'c',
    ]);
    expect(sortEntries(list, SortOrder.added).map((e) => e.id), [
      'd',
      'a',
      'c',
      'b',
    ]);
  });

  test('groups sorted pieces under era or country headings', () {
    final list = sortEntries([
      _entry('a', year: '1953'),
      _entry('b', year: '1961'),
      _entry('c', year: '2019'),
      _entry('d'),
    ], SortOrder.oldest);
    final groups = groupEntries(list, SortOrder.oldest);
    expect(groups.map((g) => g.$1), [
      '1950 to 1999',
      '2000 onward',
      'Era unknown',
    ]);
    expect(groups.first.$2.map((e) => e.id), ['a', 'b']);

    final byCountry = groupEntries(
      sortEntries([
        _entry('a', country: 'Egypt'),
        _entry('b', country: 'egypt'),
        _entry('c', country: 'Spain'),
      ], SortOrder.country),
      SortOrder.country,
    );
    expect(byCountry.map((g) => g.$2.length), [2, 1]);
    expect(groupEntries(list, SortOrder.added).single.$1, '');
  });

  test('the store counts pieces per era, oldest first', () async {
    final store = CollectionStore(MemoryStorage());
    await store.save(_entry('a', year: '2019'));
    await store.save(_entry('b', year: '1876'));
    await store.save(_entry('c', year: '1880s'));
    await store.save(_entry('d'));
    expect(store.eraCounts().map((c) => (c.key, c.value)), [
      (Era.nineteenth, 2),
      (Era.recent, 1),
      (Era.unknown, 1),
    ]);
  });
}
