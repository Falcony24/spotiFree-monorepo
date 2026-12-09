import 'package:sqflite/sqflite.dart';
import 'package:spotifree/data/daos/app_database.dart';

class PlaylistDownloadDao {
  final AppDatabase _db;

  PlaylistDownloadDao(this._db);

  Future<void> setPlaylistDownload({
    required String playlistId,
    required int totalTracks,
    required int downloadedTracks,
    required String status,
  }) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.insert(
        'playlist_downloads',
        {
          'playlist_id': playlistId,
          'total_tracks': totalTracks,
          'downloaded_tracks': downloadedTracks,
          'status': status,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> incrementDownloadedCount(String playlistId) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.rawUpdate('''
        UPDATE playlist_downloads
        SET downloaded_tracks = downloaded_tracks + 1,
            updated_at = ?
        WHERE playlist_id = ?
      ''', [DateTime.now().millisecondsSinceEpoch, playlistId]);
    });
  }

  Future<Map<String, dynamic>?> getPlaylistDownload(String playlistId) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final result = await db.query(
        'playlist_downloads',
        where: 'playlist_id = ?',
        whereArgs: [playlistId],
        limit: 1,
      );
      return result.isEmpty ? null : result.first;
    });
  }

  Future<List<Map<String, dynamic>>> getAllPlaylistDownloads() async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      return await db.query('playlist_downloads');
    });
  }

  Future<void> deletePlaylistDownload(String playlistId) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete(
        'playlist_downloads',
        where: 'playlist_id = ?',
        whereArgs: [playlistId],
      );
    });
  }
}