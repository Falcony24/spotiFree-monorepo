import 'package:spotifree/data/daos/app_database.dart';

class SyncQueueDao {
  final AppDatabase _db;

  SyncQueueDao(this._db);

  Future<void> addToSyncQueue(String entityType, String action,
      String? entityId,
      {String? payload}) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.insert('sync_queue', {
        'entity_type': entityType,
        'action': action,
        'entity_id': entityId,
        'payload': payload,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    });
  }

  /// Returns queue items that are eligible for a sync attempt right now:
  /// not yet quarantined ([maxAttempts] reached) and past their
  /// exponential backoff window ([backoffBase] * 2^attempts since the
  /// last failed attempt).
  Future<List<Map<String, dynamic>>> getPendingSyncItems({
    int? maxAttempts,
    Duration? backoffBase,
    DateTime? now,
  }) async {
    final rows = await _db.synchronized(() async {
      final db = await _db.database;
      return await db.query('sync_queue', orderBy: 'created_at ASC');
    });

    if (maxAttempts == null && backoffBase == null) return rows;

    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return rows.where((row) {
      final attempts = (row['attempts'] as int?) ?? 0;
      if (maxAttempts != null && attempts >= maxAttempts) return false;
      if (backoffBase != null && attempts > 0) {
        final lastAttempt = row['last_attempt_at'] as int?;
        if (lastAttempt != null) {
          final delayMs = backoffBase.inMilliseconds * (1 << (attempts - 1));
          if (nowMs - lastAttempt < delayMs) return false;
        }
      }
      return true;
    }).toList();
  }

  /// Items that exceeded the maximum number of attempts and are no longer
  /// retried automatically.
  Future<List<Map<String, dynamic>>> getFailedSyncItems(int maxAttempts) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      return await db.query(
        'sync_queue',
        where: 'attempts >= ?',
        whereArgs: [maxAttempts],
        orderBy: 'created_at ASC',
      );
    });
  }

  Future<void> recordSyncFailure(int id, String error) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.rawUpdate(
        'UPDATE sync_queue SET attempts = attempts + 1, last_attempt_at = ?, last_error = ? WHERE id = ?',
        [DateTime.now().millisecondsSinceEpoch, error, id],
      );
    });
  }

  /// Resets attempts so a quarantined item becomes eligible for sync again.
  Future<void> resetSyncAttempts(int id) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.update(
        'sync_queue',
        {'attempts': 0, 'last_attempt_at': null, 'last_error': null},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> removeSyncItem(int id) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
    });
  }
}
