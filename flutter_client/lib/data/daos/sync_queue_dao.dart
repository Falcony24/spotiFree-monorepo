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

  Future<List<Map<String, dynamic>>> getPendingSyncItems() async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      return await db.query('sync_queue', orderBy: 'created_at ASC');
    });
  }

  Future<void> removeSyncItem(int id) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
    });
  }
}