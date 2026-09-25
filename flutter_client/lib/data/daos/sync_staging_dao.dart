import 'package:spotifree/data/daos/app_database.dart';

class SyncStagingDao {
  final AppDatabase _db;

  SyncStagingDao(this._db);

  Future<void> stageForSync(String table) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.update(table, {'synced': 0});
    });
  }

  Future<void> removeStaleAfterSync(String table, String idColumn) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      const typeMap = <String, String>{
        'liked_tracks': 'liked_track',
        'liked_albums': 'liked_album',
        'liked_artists': 'liked_artist',
        'playlists': 'playlist',
      };
      final entityType = typeMap[table];
      if (entityType == null) return;

      await db.rawDelete('''
        DELETE FROM $table
        WHERE synced = 0
          AND $idColumn NOT IN (
            SELECT entity_id FROM sync_queue
            WHERE entity_type = ? AND entity_id IS NOT NULL
          )
      ''', [entityType]);
    });
  }
}