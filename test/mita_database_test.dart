import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/core/storage/mita_database.dart';

void main() {
  late MitaDatabase database;

  setUp(() {
    database = MitaDatabase.forTesting();
  });

  tearDown(() async {
    await database.close();
  });

  test('persists activity events and historical summaries locally', () async {
    final occurredAt = DateTime.utc(2026, 12, 24).toIso8601String();

    await database.upsertActivityEvent({
      'id': 'event-1',
      'item_id': 'quote-1',
      'event_type': 'item_opened',
      'source': 'app',
      'owner_scope': 'user:user-1',
      'occurred_at': occurredAt,
      'notification_id': null,
      'metadata': {'content_type': 'quote'},
      'synced': false,
    });

    final events = await database.readActivityEvents();
    expect(events, hasLength(1));
    expect(events.single['id'], 'event-1');
    expect(events.single['synced'], isFalse);
    expect(events.single['metadata']['content_type'], 'quote');

    await database.upsertDailyProgressCache('user:user-1', [
      {
        'progress_date': '2026-12-24',
        'activity_type': 'quote_opened',
        'count': 7,
        'metadata': <String, dynamic>{},
        'updated_at': occurredAt,
      },
    ]);
    final progress =
        await database.readDailyProgressCache('user:user-1');
    expect(progress.single['count'], 7);

    await database.upsertContentViewsCache('user:user-1', [
      {
        'item_id': 'quote-1',
        'viewed_on': '2026-12-24',
        'last_viewed_at': occurredAt,
      },
    ]);
    final views = await database.readContentViewsCache('user:user-1');
    expect(views.single['item_id'], 'quote-1');
  });

  test('stores sync checkpoints independently by account', () async {
    await database.writeSyncValue('last_sync::user-1', '2026-12-24T00:00:00Z');
    await database.writeSyncValue('last_sync::user-2', '2026-12-23T00:00:00Z');

    expect(
      await database.readSyncValue('last_sync::user-1'),
      '2026-12-24T00:00:00Z',
    );
    expect(
      await database.readSyncValue('last_sync::user-2'),
      '2026-12-23T00:00:00Z',
    );
  });
}
