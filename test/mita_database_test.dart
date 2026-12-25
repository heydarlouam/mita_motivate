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

  test('persists activity events and merges catalog cache locally', () async {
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

    await database.replaceCatalogCacheScope(
      entityType: 'item',
      scopeKey: 'items:anon:quotes:calm',
      entries: [
        {
          'entity_id': 'quote-1',
          'display_order': 1,
          'server_updated_at': occurredAt,
          'payload': {
            'id': 'quote-1',
            'title': 'First title',
            'content': 'First content',
            'categoryId': 'quotes',
            'subcategoryId': 'calm',
            'contentType': 'quote',
          },
        },
      ],
      fetchedAt: DateTime.utc(2026, 12, 24, 10),
    );

    final cached = await database.readCatalogEntries(
      entityType: 'item',
      scopeKey: 'items:anon:quotes:calm',
    );
    expect(cached, hasLength(1));
    expect(cached.single['title'], 'First title');

    await database.replaceCatalogCacheScope(
      entityType: 'item',
      scopeKey: 'items:anon:quotes:calm',
      entries: [
        {
          'entity_id': 'quote-1',
          'display_order': 2,
          'server_updated_at': '2026-12-24T10:05:00Z',
          'payload': {
            'id': 'quote-1',
            'title': 'Updated title',
            'content': 'Updated content',
            'categoryId': 'quotes',
            'subcategoryId': 'calm',
            'contentType': 'quote',
          },
        },
        {
          'entity_id': 'quote-2',
          'display_order': 3,
          'server_updated_at': occurredAt,
          'payload': {
            'id': 'quote-2',
            'title': 'Second title',
            'content': 'Second content',
            'categoryId': 'quotes',
            'subcategoryId': 'calm',
            'contentType': 'quote',
          },
        },
      ],
      fetchedAt: DateTime.utc(2026, 12, 24, 10, 5),
    );

    final merged = await database.readCatalogEntries(
      entityType: 'item',
      scopeKey: 'items:anon:quotes:calm',
    );
    expect(merged, hasLength(2));
    expect(merged.first['title'], 'Updated title');
    expect(
      await database.readCatalogLastSuccessfulFetch(
        'items:anon:quotes:calm',
      ),
      DateTime.utc(2026, 12, 24, 10, 5),
    );

    // Catalog visibility scopes are isolated: an anonymous cache must never
    // expose items fetched under a signed-in account's RLS permissions.
    await database.replaceCatalogCacheScope(
      entityType: 'item',
      scopeKey: 'items:user:user-1:quotes:calm',
      entries: [
        {
          'entity_id': 'paid-1',
          'display_order': 1,
          'server_updated_at': occurredAt,
          'payload': {'id': 'paid-1', 'title': 'Private account item'},
        },
      ],
      fetchedAt: DateTime.utc(2026, 12, 24, 10),
    );
    final anonymousRows = await database.readAllCatalogEntries(
      entityType: 'item',
      scopePrefix: 'items:anon:',
    );
    expect(anonymousRows.map((row) => row['id']), contains('quote-1'));
    expect(anonymousRows.map((row) => row['id']), isNot(contains('paid-1')));

    await database.clearAccountData('user-1');
    final accountRowsAfterLogout = await database.readCatalogEntries(
      entityType: 'item',
      scopeKey: 'items:user:user-1:quotes:calm',
    );
    final anonymousRowsAfterLogout = await database.readAllCatalogEntries(
      entityType: 'item',
      scopePrefix: 'items:anon:',
    );
    expect(accountRowsAfterLogout, isEmpty);
    expect(anonymousRowsAfterLogout.map((row) => row['id']), contains('quote-1'));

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
