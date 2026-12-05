import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:path_provider/path_provider.dart';
import 'package:image/image.dart' as img;

import '../models/entry.dart';
import 'era.dart';

/// Optional fields the owner can show in the public gallery. The country,
/// denomination and kind are always shown; notes, keys and Claude's
/// confidence never are.
enum PublicField {
  photo('Photo'),
  year('Year and era'),
  currency('Currency'),
  material('Material'),
  description('What it shows'),
  numista('Numista link');

  const PublicField(this.label);
  final String label;
}

/// Where entries, photos and settings live. Hive on the device (IndexedDB on
/// the web); an in-memory version for tests.
abstract class CollectionStorage {
  Iterable<String> entries();
  Future<void> putEntry(String id, String json);
  Future<void> deleteEntry(String id);
  Uint8List? photo(String id);
  Future<void> putPhoto(String id, Uint8List bytes);
  String? setting(String key);
  Future<void> setSetting(String key, String? value);
}

class HiveStorage implements CollectionStorage {
  HiveStorage._(this._entries, this._photos, this._settings);

  final Box<String> _entries;
  final Box<Uint8List> _photos;
  final Box<String> _settings;

  static Future<HiveStorage> open() async {
    // On the web Hive uses IndexedDB and needs no folder.
    if (!kIsWeb) {
      Hive.init((await getApplicationDocumentsDirectory()).path);
    }
    return HiveStorage._(
      await Hive.openBox<String>('entries'),
      await Hive.openBox<Uint8List>('photos'),
      await Hive.openBox<String>('settings'),
    );
  }

  @override
  Iterable<String> entries() => _entries.values;
  @override
  Future<void> putEntry(String id, String json) => _entries.put(id, json);
  @override
  Future<void> deleteEntry(String id) async {
    await _entries.delete(id);
    await _photos.delete(id);
  }

  @override
  Uint8List? photo(String id) => _photos.get(id);
  @override
  Future<void> putPhoto(String id, Uint8List bytes) => _photos.put(id, bytes);
  @override
  String? setting(String key) => _settings.get(key);
  @override
  Future<void> setSetting(String key, String? value) =>
      value == null ? _settings.delete(key) : _settings.put(key, value);
}

class MemoryStorage implements CollectionStorage {
  final _entries = <String, String>{};
  final _photos = <String, Uint8List>{};
  final _settings = <String, String>{};

  @override
  Iterable<String> entries() => _entries.values;
  @override
  Future<void> putEntry(String id, String json) async => _entries[id] = json;
  @override
  Future<void> deleteEntry(String id) async {
    _entries.remove(id);
    _photos.remove(id);
  }

  @override
  Uint8List? photo(String id) => _photos[id];
  @override
  Future<void> putPhoto(String id, Uint8List bytes) async =>
      _photos[id] = bytes;
  @override
  String? setting(String key) => _settings[key];
  @override
  Future<void> setSetting(String key, String? value) async =>
      value == null ? _settings.remove(key) : _settings[key] = value;
}

class CollectionStore extends ChangeNotifier {
  CollectionStore(this._storage) {
    _entries = [
      for (final raw in _storage.entries())
        Entry.fromJson(jsonDecode(raw) as Map<String, Object?>),
    ]..sort((a, b) => b.addedAt.compareTo(a.addedAt));
  }

  final CollectionStorage _storage;
  late List<Entry> _entries;

  /// Newest first.
  List<Entry> get entries => List.unmodifiable(_entries);
  int get coins => _entries.where((e) => e.kind == 'coin').length;
  int get banknotes => _entries.where((e) => e.kind == 'banknote').length;
  int get countries => _entries
      .map((e) => e.country.trim().toLowerCase())
      .where((c) => c.isNotEmpty)
      .toSet()
      .length;

  Entry? byId(String id) {
    for (final e in _entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  Uint8List? photo(String id) => _storage.photo(id);

  String? get apiKey {
    final k = _storage.setting('apiKey');
    return k == null || k.isEmpty ? null : k;
  }

  Future<void> setApiKey(String? key) async {
    await _storage.setSetting('apiKey', key?.trim());
    notifyListeners();
  }

  /// The owner's own Numista API key, if one is saved.
  String? get numistaKey {
    final k = _storage.setting('numistaKey');
    return k == null || k.isEmpty ? null : k;
  }

  Future<void> setNumistaKey(String? key) async {
    await _storage.setSetting('numistaKey', key?.trim());
    notifyListeners();
  }

  /// The fields the owner chose to show in the public gallery; all of them
  /// until a choice is saved.
  Set<PublicField> get publicFields {
    final raw = _storage.setting('publicFields');
    if (raw == null) return PublicField.values.toSet();
    final names = raw.split(',');
    return PublicField.values.where((f) => names.contains(f.name)).toSet();
  }

  Future<void> setPublicFields(Set<PublicField> fields) async {
    await _storage.setSetting(
      'publicFields',
      [
        for (final f in PublicField.values)
          if (fields.contains(f)) f.name,
      ].join(','),
    );
    notifyListeners();
  }

  Future<void> save(Entry entry, {Uint8List? photo}) async {
    if (photo != null) await _storage.putPhoto(entry.id, photo);
    await _storage.putEntry(entry.id, jsonEncode(entry.toJson()));
    _entries
      ..removeWhere((e) => e.id == entry.id)
      ..add(entry)
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    notifyListeners();
  }

  Future<void> delete(String id) async {
    await _storage.deleteEntry(id);
    _entries.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  /// A small JPEG of a piece's photo as a data URL, or null without a photo.
  String? _thumb(String id, int width) {
    final bytes = _storage.photo(id);
    if (bytes == null) return null;
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final small = decoded.width > width
        ? img.copyResize(decoded, width: width)
        : decoded;
    return 'data:image/jpeg;base64,'
        '${base64Encode(img.encodeJpg(small, quality: 78))}';
  }

  /// A full backup: every field, notes and Numista details included, each
  /// entry with a small JPEG thumbnail. For moving to another device; never
  /// for publishing. Keys are settings, not entries, so they are not in it.
  String exportBackup({int thumbWidth = 320}) {
    final items = <Map<String, Object?>>[];
    for (final e in _entries) {
      final json = e.toJson();
      final thumb = _thumb(e.id, thumbWidth);
      if (thumb != null) json['thumb'] = thumb;
      items.add(json);
    }
    return const JsonEncoder.withIndent('  ').convert({
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'entries': items,
    });
  }

  /// The collection for the public gallery (the portfolio reads it from
  /// `public/collection.json`): only the country, denomination, kind and the
  /// [fields] the owner chose. Notes, keys and Claude's confidence are never
  /// included, and neither are Numista's pictures, which belong to their
  /// owners.
  String exportPublic(Set<PublicField> fields, {int thumbWidth = 320}) {
    final items = <Map<String, Object?>>[];
    for (final e in _entries) {
      final n = e.numista;
      String? thumb;
      if (fields.contains(PublicField.photo)) thumb = _thumb(e.id, thumbWidth);
      final era = eraOf(e);
      items.add({
        'id': e.id,
        'kind': e.kind,
        'country': e.country,
        'denomination': e.denomination,
        if (fields.contains(PublicField.year)) ...{
          'year': e.year.isEmpty && n != null ? n.years : e.year,
          if (era != Era.unknown) 'era': era.label,
        },
        if (fields.contains(PublicField.currency)) 'currency': e.currency,
        if (fields.contains(PublicField.material))
          'material': e.material.isEmpty && n != null
              ? n.composition
              : e.material,
        if (fields.contains(PublicField.description))
          'description': e.description,
        if (fields.contains(PublicField.numista) && n != null)
          'numista': {
            'id': n.id,
            'title': n.title,
            'url': n.url,
            if (n.references.isNotEmpty) 'reference': n.references.first,
          },
        'thumb': ?thumb,
      });
    }
    return const JsonEncoder.withIndent('  ').convert({
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'entries': items,
    });
  }

  /// Adds the pieces from a backup (or a gallery export) that are not in the
  /// collection yet, with their thumbnails as photos. Returns how many were
  /// added; throws [FormatException] if the file is not an export.
  Future<int> importJson(String text) async {
    final Object? json;
    try {
      json = jsonDecode(text);
    } catch (_) {
      throw const FormatException('This file is not JSON.');
    }
    final list = json is Map ? json['entries'] : null;
    if (list is! List) {
      throw const FormatException('This file is not a Collector export.');
    }
    var added = 0;
    for (final raw in list) {
      if (raw is! Map<String, Object?> || raw['id'] is! String) continue;
      if (byId(raw['id']! as String) != null) continue;
      final Entry entry;
      try {
        entry = Entry.fromJson(raw);
      } catch (_) {
        continue;
      }
      Uint8List? photo;
      final thumb = raw['thumb'];
      if (thumb is String && thumb.startsWith('data:image/jpeg;base64,')) {
        try {
          photo = base64Decode(thumb.substring(thumb.indexOf(',') + 1));
        } catch (_) {}
      }
      await save(entry, photo: photo);
      added++;
    }
    return added;
  }

  /// Pieces matching a search over name, country, currency, year and notes.
  List<Entry> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return entries;
    return entries
        .where(
          (e) => [
            e.denomination,
            e.country,
            e.currency,
            e.year,
            e.material,
            e.notes,
            e.description,
          ].any((f) => f.toLowerCase().contains(q)),
        )
        .toList();
  }

  /// How many pieces fall in each era, oldest era first; empty eras left out.
  List<MapEntry<Era, int>> eraCounts() {
    final counts = <Era, int>{};
    for (final e in _entries) {
      final era = eraOf(e);
      counts[era] = (counts[era] ?? 0) + 1;
    }
    return [
      for (final era in Era.values)
        if (counts[era] != null) MapEntry(era, counts[era]!),
    ];
  }

  /// How many pieces come from each country, most first.
  List<MapEntry<String, int>> countryCounts() {
    final counts = <String, int>{};
    final names = <String, String>{};
    for (final e in _entries) {
      final c = e.country.trim();
      if (c.isEmpty) continue;
      final key = c.toLowerCase();
      names.putIfAbsent(key, () => c);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts.entries.map((e) => MapEntry(names[e.key]!, e.value)).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
  }
}

/// A short, sortable, unique-enough id.
String newEntryId() {
  final now = DateTime.now().microsecondsSinceEpoch;
  return now.toRadixString(36);
}
