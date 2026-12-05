import '../models/entry.dart';

/// Broad periods for grouping and sorting pieces, oldest first.
enum Era {
  ancient('Ancient', 'before 500', -100000),
  medieval('Medieval', '500 to 1499', 500),
  earlyModern('1500 to 1799', '', 1500),
  nineteenth('1800s', '', 1800),
  earlyTwentieth('1900 to 1949', '', 1900),
  lateTwentieth('1950 to 1999', '', 1950),
  recent('2000 onward', '', 2000),
  unknown('Era unknown', '', 1 << 30);

  const Era(this.label, this.hint, this.start);

  final String label;

  /// Extra words for the eras whose label is not a span of years.
  final String hint;

  /// The first year of the era, used to sort pieces that only name one.
  final int start;

  static Era of(int year) {
    if (year < 500) return ancient;
    if (year < 1500) return medieval;
    if (year < 1800) return earlyModern;
    if (year < 1900) return nineteenth;
    if (year < 1950) return earlyTwentieth;
    if (year < 2000) return lateTwentieth;
    return recent;
  }
}

/// Words that place a piece in an era when it has no year.
const _eraWords = {
  'ancient': Era.ancient,
  'antiquity': Era.ancient,
  'roman': Era.ancient,
  'greek': Era.ancient,
  'hellenistic': Era.ancient,
  'ptolemaic': Era.ancient,
  'pharaonic': Era.ancient,
  'celtic': Era.ancient,
  'byzantine': Era.medieval,
  'medieval': Era.medieval,
  'middle ages': Era.medieval,
  'crusader': Era.medieval,
  'fatimid': Era.medieval,
  'mamluk': Era.medieval,
  'abbasid': Era.medieval,
  'umayyad': Era.medieval,
  'victorian': Era.nineteenth,
};

final _century = RegExp(
  r'(\d{1,2})\s*(?:st|nd|rd|th)[\s-]*(?:century|cent\.?|c\.)(\s*(?:bce?\b|b\.c\.))?',
);
final _number = RegExp(r'\d+');
final _bc = RegExp(r'\b(?:bce?\b|b\.c\.)');
final _ad = RegExp(r'\b(?:ad|a\.d\.|ce)\s*$');
final _hijriAfter = RegExp(r'^\s*(?:ah\b|a\.h\.|h\b)');
final _hijriBefore = RegExp(r'\b(?:ah|a\.h\.)\s*$');

/// The Gregorian year a "year or era" text points to, for sorting: the first
/// year it names (the start of a range or decade), negative for BC. Hijri
/// years marked "AH" are converted. Null when the text names no year.
int? yearOf(String text) {
  final t = text.toLowerCase();
  if (t.trim().isEmpty) return null;

  final century = _century.firstMatch(t);
  if (century != null) {
    final n = int.parse(century.group(1)!);
    if (n == 0) return null;
    return century.group(2) != null ? -n * 100 : (n - 1) * 100;
  }

  int? hijri;
  for (final m in _number.allMatches(t)) {
    final n = int.parse(m.group(0)!);
    final before = t.substring(0, m.start);
    final after = t.substring(m.end);
    // "305–30 BC": a BC anywhere later covers the whole range.
    if (_bc.hasMatch(after)) return -n;
    if (_hijriAfter.hasMatch(after) || _hijriBefore.hasMatch(before)) {
      hijri ??= (n * 0.970224 + 621.5774).round();
      continue;
    }
    // Short numbers are years only when marked AD; otherwise they are more
    // likely a day, a grade or part of a name.
    if (m.group(0)!.length >= 3 || _ad.hasMatch(before)) {
      if (n <= DateTime.now().year + 1) return n;
    }
  }
  return hijri;
}

/// Where a piece sits in time: from its year or era, or failing that, from
/// the years of its Numista entry.
int? sortYear(Entry e) {
  final y = yearOf(e.year);
  if (y != null) return y;
  final words = _eraFromWords(e.year);
  if (words != null) return words.start;
  return e.numista?.minYear;
}

Era eraOf(Entry e) {
  final y = yearOf(e.year);
  if (y != null) return Era.of(y);
  final words = _eraFromWords(e.year);
  if (words != null) return words;
  final n = e.numista?.minYear;
  return n == null ? Era.unknown : Era.of(n);
}

Era? _eraFromWords(String text) {
  final t = text.toLowerCase();
  for (final MapEntry(:key, :value) in _eraWords.entries) {
    if (RegExp('\\b$key\\b').hasMatch(t)) return value;
  }
  return null;
}

/// How the collection can be ordered.
enum SortOrder {
  added('Recently added'),
  oldest('Oldest first'),
  newest('Newest first'),
  country('Country');

  const SortOrder(this.label);
  final String label;
}

/// [entries] in the given order. Pieces with no known year go last when
/// sorting by age; ties keep the newest additions first.
List<Entry> sortEntries(Iterable<Entry> entries, SortOrder order) {
  final list = entries.toList();
  int added(Entry a, Entry b) => b.addedAt.compareTo(a.addedAt);
  switch (order) {
    case SortOrder.added:
      list.sort(added);
    case SortOrder.oldest:
    case SortOrder.newest:
      final years = {for (final e in list) e.id: sortYear(e)};
      list.sort((a, b) {
        final ya = years[a.id], yb = years[b.id];
        if (ya == null || yb == null) {
          if (ya != yb) return ya == null ? 1 : -1;
          return added(a, b);
        }
        final c = order == SortOrder.oldest
            ? ya.compareTo(yb)
            : yb.compareTo(ya);
        return c != 0 ? c : added(a, b);
      });
    case SortOrder.country:
      list.sort((a, b) {
        final ca = a.country.trim().toLowerCase();
        final cb = b.country.trim().toLowerCase();
        if (ca.isEmpty != cb.isEmpty) return ca.isEmpty ? 1 : -1;
        final c = ca.compareTo(cb);
        return c != 0 ? c : added(a, b);
      });
  }
  return list;
}

/// Splits already-sorted [entries] into runs that share a heading: the era
/// when sorting by age, the country when sorting by country, and nothing
/// (one unnamed group) for recently added.
List<(String, List<Entry>)> groupEntries(List<Entry> entries, SortOrder order) {
  if (order == SortOrder.added) return [('', entries)];
  final groups = <(String, List<Entry>)>[];
  for (final e in entries) {
    final heading = switch (order) {
      SortOrder.country =>
        e.country.trim().isEmpty ? 'Country unknown' : e.country.trim(),
      _ => eraOf(e).label,
    };
    if (groups.isNotEmpty &&
        groups.last.$1.toLowerCase() == heading.toLowerCase()) {
      groups.last.$2.add(e);
    } else {
      groups.add((heading, [e]));
    }
  }
  return groups;
}
