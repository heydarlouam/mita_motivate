import 'dart:convert';

import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/core/storage/mita_database.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Routes operational favorites and reminder state to Drift/SQLite while
/// preserving the existing AppStorage API for the rest of the application.
///
/// Existing SharedPreferences values are imported once during startup. The
/// in-memory snapshot keeps the synchronous AppStorage getters compatible
/// with current providers; every write is persisted to SQLite before returning.
class DatabaseBackedAppStorage implements AppStorage {
  DatabaseBackedAppStorage({
    required AppStorage legacyStorage,
    required SharedPreferences preferences,
    required MitaDatabase database,
  })  : _legacyStorage = legacyStorage,
        _preferences = preferences,
        _database = database;

  final AppStorage _legacyStorage;
  final SharedPreferences _preferences;
  final MitaDatabase _database;
  final Map<String, _StoredValue> _cache = <String, _StoredValue>{};

  bool _isDatabaseKey(String key) {
    return key.contains(StorageKeys.favoritesItemIds) ||
        key.startsWith('favorites_pending_ops_v1::') ||
        key.startsWith('favorites_item_snapshots_v1::') ||
        key.contains('notif_configs_v1') ||
        key.contains('notif_rules_v1') ||
        key.contains('notif_item_texts_v1') ||
        key.contains('notif_onboarding_seen_v1') ||
        key.contains(StorageKeys.notificationsSyncPending);
  }

  /// Must run before providers are constructed so synchronous reads see the
  /// complete SQLite snapshot and no provider observes half-migrated state.
  Future<void> initialize() async {
    final rows = await _database.readLocalDomainStorage();
    for (final row in rows) {
      final key = row['key']?.toString() ?? '';
      if (key.isEmpty) continue;
      _cache[key] = _StoredValue(
        value: row['value']?.toString() ?? '',
        type: row['type']?.toString() ?? 'string',
      );
    }

    // One-time, lossless migration of only the requested domains.
    for (final key in _preferences.getKeys().where(_isDatabaseKey).toList()) {
      final existing = _cache[key];
      if (existing == null) {
        final raw = _preferences.get(key);
        if (raw != null) {
          final stored = _fromLegacyValue(key, raw);
          await _database.writeLocalDomainStorage(
            key: key,
            value: stored.value,
            type: stored.type,
          );
          _cache[key] = stored;
        }
      }
      // SQLite wins if a prior migration already completed. Removing the
      // legacy copy prevents two stores from diverging after this point.
      await _preferences.remove(key);
    }
  }

  _StoredValue _fromLegacyValue(String key, Object raw) {
    if (key.contains(StorageKeys.favoritesItemIds) || raw is List) {
      final values = raw is List
          ? raw.whereType<String>().toList(growable: false)
          : _decodeStringList(raw.toString());
      return _StoredValue(value: jsonEncode(values), type: 'string_list');
    }
    if (raw is bool) return _StoredValue(value: raw.toString(), type: 'bool');
    if (raw is int) return _StoredValue(value: raw.toString(), type: 'int');
    if (raw is double) return _StoredValue(value: raw.toString(), type: 'double');
    if (key.endsWith('::revision') && raw is String) {
      final parsed = int.tryParse(raw);
      if (parsed != null) return _StoredValue(value: parsed.toString(), type: 'int');
    }
    return _StoredValue(value: raw.toString(), type: 'string');
  }

  List<String> _decodeStringList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.whereType<String>().toList();
    } catch (_) {}
    return <String>[];
  }

  Future<void> _write(String key, String value, String type) async {
    if (!_isDatabaseKey(key)) {
      switch (type) {
        case 'string':
          await _legacyStorage.setString(key, value);
          return;
        case 'int':
          await _legacyStorage.setInt(key, int.parse(value));
          return;
        case 'bool':
          await _legacyStorage.setBool(key, value == 'true');
          return;
        case 'double':
          await _legacyStorage.setDouble(key, double.parse(value));
          return;
        case 'string_list':
          await _legacyStorage.setStringList(key, _decodeStringList(value));
          return;
      }
    }
    await _database.writeLocalDomainStorage(key: key, value: value, type: type);
    _cache[key] = _StoredValue(value: value, type: type);
  }

  _StoredValue? _read(String key) =>
      _isDatabaseKey(key) ? _cache[key] : null;

  @override
  Future<void> setString(String key, String value) async {
    if (!_isDatabaseKey(key)) return _legacyStorage.setString(key, value);
    await _write(key, value, 'string');
  }

  @override
  String? getString(String key) {
    final value = _read(key);
    if (value == null) return _legacyStorage.getString(key);
    // Preserve the previous SharedPreferences contract: string-list values
    // were stored as JSON strings and some existing callers test getString.
    return value.type == 'string_list' || value.type == 'string'
        ? value.value
        : null;
  }

  @override
  Future<void> setInt(String key, int value) async {
    if (!_isDatabaseKey(key)) return _legacyStorage.setInt(key, value);
    await _write(key, value.toString(), 'int');
  }

  @override
  int? getInt(String key) {
    final value = _read(key);
    if (value == null) return _legacyStorage.getInt(key);
    return value.type == 'int' ? int.tryParse(value.value) : null;
  }

  @override
  Future<void> setBool(String key, bool value) async {
    if (!_isDatabaseKey(key)) return _legacyStorage.setBool(key, value);
    await _write(key, value.toString(), 'bool');
  }

  @override
  bool? getBool(String key) {
    final value = _read(key);
    if (value == null) return _legacyStorage.getBool(key);
    if (value.type != 'bool') return null;
    return value.value == 'true';
  }

  @override
  Future<void> setDouble(String key, double value) async {
    if (!_isDatabaseKey(key)) return _legacyStorage.setDouble(key, value);
    await _write(key, value.toString(), 'double');
  }

  @override
  double? getDouble(String key) {
    final value = _read(key);
    if (value == null) return _legacyStorage.getDouble(key);
    return value.type == 'double' ? double.tryParse(value.value) : null;
  }

  @override
  Future<void> setStringList(String key, List<String> values) async {
    final unique = values.toSet().toList(growable: false);
    if (!_isDatabaseKey(key)) {
      return _legacyStorage.setStringList(key, unique);
    }
    await _write(key, jsonEncode(unique), 'string_list');
  }

  @override
  List<String> getStringList(String key) {
    final value = _read(key);
    if (value == null) return _legacyStorage.getStringList(key);
    if (value.type == 'string_list' || value.type == 'string') {
      return _decodeStringList(value.value);
    }
    return <String>[];
  }

  @override
  Future<void> remove(String key) async {
    if (_isDatabaseKey(key)) {
      await _database.deleteLocalDomainStorage(key);
      _cache.remove(key);
      // Clean any interrupted/legacy duplicate as well.
      await _preferences.remove(key);
      return;
    }
    await _legacyStorage.remove(key);
  }

  @override
  Future<void> reload() async {
    await _legacyStorage.reload();
    final rows = await _database.readLocalDomainStorage();
    _cache
      ..clear()
      ..addEntries(rows.map((row) {
        final key = row['key']?.toString() ?? '';
        return MapEntry(
          key,
          _StoredValue(
            value: row['value']?.toString() ?? '',
            type: row['type']?.toString() ?? 'string',
          ),
        );
      }));
  }
}

class _StoredValue {
  const _StoredValue({required this.value, required this.type});

  final String value;
  final String type;
}
