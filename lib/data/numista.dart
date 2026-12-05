import 'dart:convert';

import 'package:http/http.dart' as http;

/// "1959–1969", "1959" or "" from Numista's first and last years.
String yearRange(int? from, int? to) {
  if (from == null && to == null) return '';
  if (from == null || to == null || from == to) return '${from ?? to}';
  return '$from–$to';
}

int? _int(Object? v) => v is num ? v.toInt() : null;
double? _double(Object? v) => v is num ? v.toDouble() : null;
String _str(Object? v) => v is String ? v.trim() : '';

/// A catalogue entry from a search: enough to pick the right one.
class NumistaMatch {
  const NumistaMatch({
    required this.id,
    required this.title,
    this.issuer = '',
    this.minYear,
    this.maxYear,
    this.thumbnail = '',
    this.category = '',
  });

  final int id;
  final String title;
  final String issuer;
  final int? minYear;
  final int? maxYear;

  /// URL of the obverse thumbnail on numista.com, or empty.
  final String thumbnail;

  /// `coin`, `banknote` or `exonumia` when Numista says.
  final String category;

  String get years => yearRange(minYear, maxYear);

  factory NumistaMatch.fromApi(Map<String, Object?> j) {
    final issuer = j['issuer'];
    return NumistaMatch(
      id: _int(j['id']) ?? 0,
      title: _str(j['title']),
      issuer: issuer is Map ? _str(issuer['name']) : '',
      minYear: _int(j['min_year']),
      maxYear: _int(j['max_year']),
      thumbnail: _str(j['obverse_thumbnail']),
      category: _str(j['category']),
    );
  }
}

/// One side's catalogue picture, with its owner's credit.
class NumistaImage {
  const NumistaImage({
    required this.picture,
    this.thumbnail = '',
    this.copyright = '',
  });

  final String picture;
  final String thumbnail;
  final String copyright;

  static NumistaImage? fromApi(Object? side) {
    if (side is! Map) return null;
    final picture = _str(side['picture']);
    final thumbnail = _str(side['thumbnail']);
    if (picture.isEmpty && thumbnail.isEmpty) return null;
    return NumistaImage(
      picture: picture.isEmpty ? thumbnail : picture,
      thumbnail: thumbnail,
      copyright: _str(side['picture_copyright']),
    );
  }

  Map<String, Object?> toJson() => {
    'picture': picture,
    'thumbnail': thumbnail,
    'copyright': copyright,
  };

  static NumistaImage? fromJson(Object? j) => j is Map<String, Object?>
      ? NumistaImage(
          picture: _str(j['picture']),
          thumbnail: _str(j['thumbnail']),
          copyright: _str(j['copyright']),
        )
      : null;
}

/// The catalogue details kept with a piece once it is linked to Numista.
class NumistaDetails {
  const NumistaDetails({
    required this.id,
    required this.title,
    required this.url,
    this.issuer = '',
    this.minYear,
    this.maxYear,
    this.value = '',
    this.composition = '',
    this.weight,
    this.size,
    this.references = const [],
    this.obverse,
    this.reverse,
  });

  /// The Numista type number (N#).
  final int id;
  final String title;
  final String url;
  final String issuer;
  final int? minYear;
  final int? maxYear;

  /// Face value as Numista writes it, e.g. "1 Pound".
  final String value;
  final String composition;

  /// Grams.
  final double? weight;

  /// Millimetres (diameter, or the longest side of a banknote).
  final double? size;

  /// Catalogue references, e.g. "KM# 926".
  final List<String> references;
  final NumistaImage? obverse;
  final NumistaImage? reverse;

  String get years => yearRange(minYear, maxYear);

  /// The page for this type on numista.com.
  static String pageFor(int id) =>
      'https://en.numista.com/catalogue/pieces$id.html';

  factory NumistaDetails.fromApi(Map<String, Object?> j) {
    final id = _int(j['id']) ?? 0;
    final issuer = j['issuer'];
    final value = j['value'];
    final composition = j['composition'];
    final refs = j['references'];
    final url = _str(j['url']);
    return NumistaDetails(
      id: id,
      title: _str(j['title']),
      url: url.startsWith('https://') ? url : pageFor(id),
      issuer: issuer is Map ? _str(issuer['name']) : '',
      minYear: _int(j['min_year']),
      maxYear: _int(j['max_year']),
      value: value is Map ? _str(value['text']) : '',
      composition: composition is Map ? _str(composition['text']) : '',
      weight: _double(j['weight']),
      size: _double(j['size']),
      references: [
        if (refs is List)
          for (final r in refs)
            if (r is Map && r['catalogue'] is Map)
              '${_str((r['catalogue'] as Map)['code'])}# ${_str(r['number'])}',
      ],
      obverse: NumistaImage.fromApi(j['obverse']),
      reverse: NumistaImage.fromApi(j['reverse']),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'url': url,
    'issuer': issuer,
    'minYear': minYear,
    'maxYear': maxYear,
    'value': value,
    'composition': composition,
    'weight': weight,
    'size': size,
    'references': references,
    'obverse': obverse?.toJson(),
    'reverse': reverse?.toJson(),
  };

  static NumistaDetails? fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = _int(raw['id']);
    if (id == null) return null;
    final url = _str(raw['url']);
    final refs = raw['references'];
    return NumistaDetails(
      id: id,
      title: _str(raw['title']),
      url: url.startsWith('https://') ? url : pageFor(id),
      issuer: _str(raw['issuer']),
      minYear: _int(raw['minYear']),
      maxYear: _int(raw['maxYear']),
      value: _str(raw['value']),
      composition: _str(raw['composition']),
      weight: _double(raw['weight']),
      size: _double(raw['size']),
      references: [
        if (refs is List)
          for (final r in refs)
            if (r is String) r,
      ],
      obverse: NumistaImage.fromJson(raw['obverse']),
      reverse: NumistaImage.fromJson(raw['reverse']),
    );
  }
}

class NumistaException implements Exception {
  const NumistaException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Looks pieces up in the Numista catalogue straight from the device with the
/// owner's own key. The key is only ever sent to api.numista.com.
class NumistaClient {
  NumistaClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client();

  final http.Client _client;

  /// How long to wait for Numista before saying it cannot be reached.
  final Duration timeout;

  static const host = 'api.numista.com';
  static const _base = '/v3';

  /// Search text for a piece: its denomination and country.
  static String queryFor({
    required String denomination,
    required String country,
  }) => [
    denomination,
    country,
  ].map((s) => s.trim()).where((s) => s.isNotEmpty).join(' ');

  /// Catalogue types matching [query], the likeliest first: Numista's own
  /// relevance, then pieces of the right [kind] whose years include [year].
  Future<List<NumistaMatch>> search(
    String query, {
    required String apiKey,
    String kind = '',
    int? year,
    int count = 8,
  }) async {
    if (query.trim().isEmpty) return const [];
    final body = await _get('/types', apiKey, {
      'q': query.trim(),
      'lang': 'en',
      'order': 'relevance',
      'count': '$count',
    });
    final list = body['types'];
    if (list is! List) return const [];
    final found = [
      for (final t in list)
        if (t is Map<String, Object?>) NumistaMatch.fromApi(t),
    ].where((m) => m.id > 0 && m.title.isNotEmpty).toList();
    int score(NumistaMatch m) {
      var s = 0;
      if (kind.isNotEmpty && m.category == kind) s += 1;
      if (year != null &&
          m.minYear != null &&
          year >= m.minYear! &&
          year <= (m.maxYear ?? m.minYear!)) {
        s += 2;
      }
      return s;
    }

    // A stable sort, so Numista's order breaks ties.
    final ranked = [for (var i = 0; i < found.length; i++) (i, found[i])]
      ..sort((a, b) {
        final byScore = score(b.$2).compareTo(score(a.$2));
        return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
      });
    return [for (final r in ranked) r.$2];
  }

  /// Everything the app keeps about one catalogue type.
  Future<NumistaDetails> details(int id, {required String apiKey}) async {
    final body = await _get('/types/$id', apiKey, {'lang': 'en'});
    final details = NumistaDetails.fromApi(body);
    if (details.id <= 0) {
      throw const NumistaException('Numista sent no details for this piece.');
    }
    return details;
  }

  Future<Map<String, Object?>> _get(
    String path,
    String apiKey,
    Map<String, String> query,
  ) async {
    final http.Response res;
    try {
      res = await _client
          .get(
            Uri.https(host, '$_base$path', query),
            headers: {'Numista-API-Key': apiKey, 'accept': 'application/json'},
          )
          .timeout(timeout);
    } catch (_) {
      throw const NumistaException(
        'Could not reach Numista. Check the connection and try again.',
      );
    }
    Map<String, Object?>? body;
    try {
      final v = jsonDecode(res.body);
      if (v is Map<String, Object?>) body = v;
    } catch (_) {}
    if (res.statusCode != 200) {
      final message = body?['error_message'];
      throw NumistaException(switch (res.statusCode) {
        401 => 'The Numista key was not accepted. Check it in Settings.',
        404 => 'Numista has no such catalogue entry.',
        429 =>
          'Numista says there have been too many requests, or the monthly '
              'quota is used up. Try again later.',
        _ =>
          'Numista returned an error (${res.statusCode})'
              '${message is String ? ': $message' : '.'}',
      });
    }
    if (body == null) {
      throw const NumistaException('Numista sent an unreadable reply.');
    }
    return body;
  }
}
