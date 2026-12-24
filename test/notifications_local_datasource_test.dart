import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/core/settings/notifications_local_datasource.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';

class _MemoryStorage implements AppStorage {
  final Map<String, Object> values = {};

  @override
  String? getString(String key) => values[key] as String?;

  @override
  Future<void> setString(String key, String value) async { values[key] = value; }

  @override
  int? getInt(String key) => values[key] as int?;

  @override
  Future<void> setInt(String key, int value) async { values[key] = value; }

  @override
  bool? getBool(String key) => values[key] as bool?;

  @override
  Future<void> setBool(String key, bool value) async { values[key] = value; }

  @override
  double? getDouble(String key) => values[key] as double?;

  @override
  Future<void> setDouble(String key, double value) async { values[key] = value; }

  @override
  List<String> getStringList(String key) =>
      List<String>.from(values[key] as List<String>? ?? const []);

  @override
  Future<void> setStringList(String key, List<String> value) async {
    values[key] = List<String>.from(value);
  }

  @override
  Future<void> remove(String key) async { values.remove(key); }

  @override
  Future<void> reload() async {}
}

void main() {
  test('reminder item text is persisted locally and can be loaded', () async {
    final storage = _MemoryStorage();
    final source = NotificationsLocalDataSource(storage);

    await source.saveItemText(
      'quote-1',
      title: 'A reminder',
      body: 'A local reminder body',
    );

    expect(source.loadItemText('quote-1'), {
      'title': 'A reminder',
      'body': 'A local reminder body',
    });
  });

  test('guest reminder text fills gaps in an existing account cache', () async {
    final storage = _MemoryStorage();
    storage.values['user_user-1::notif_item_texts_v1'] =
        '{"account-item":{"title":"Account title","body":"Account body"}}';
    storage.values['guest::notif_item_texts_v1'] =
        '{"guest-item":{"title":"Guest title","body":"Guest body"},'
        '"account-item":{"title":"Guest overwrite","body":"Guest body"}}';

    final source = NotificationsLocalDataSource(storage);
    await source.setScope('user-1');

    expect(source.loadItemText('guest-item'), {
      'title': 'Guest title',
      'body': 'Guest body',
    });
    expect(source.loadItemText('account-item'), {
      'title': 'Account title',
      'body': 'Account body',
    });
  });

  test('reminder item text migrates with guest notification scope', () async {
    final storage = _MemoryStorage();
    final source = NotificationsLocalDataSource(storage);

    await source.saveItemText(
      'quote-1',
      title: 'Guest title',
      body: 'Guest body',
    );
    await source.setScope('user-1');

    expect(source.loadItemText('quote-1'), {
      'title': 'Guest title',
      'body': 'Guest body',
    });
    // Guest data remains available until Central Sync succeeds.
    expect(storage.getString('guest::notif_item_texts_v1'), isNotNull);
    await source.clearGuestScope();
    expect(storage.getString('guest::notif_item_texts_v1'), isNull);
  });
}
