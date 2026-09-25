import 'package:sqflite/sqflite.dart';
import 'package:spotifree/data/daos/app_database.dart';
import 'package:spotifree/models/track.dart';

class DownloadedTracksDao {
  final AppDatabase _db;

  DownloadedTracksDao(this._db);

  Future<void> addDownloadedTrack(Track track, String filePath) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.insert('downloaded_tracks', {
        'track_id': track.id,
        'file_path': filePath,
        'title': track.title,
        'artist': track.artist,
        'duration': track.duration,
        'downloaded_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> removeDownloadedTrack(String trackId) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete('downloaded_tracks',
          where: 'track_id = ?', whereArgs: [trackId]);
    });
  }

  Future<List<Track>> getDownloadedTracks() async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final maps = await db.query('downloaded_tracks');
      return maps.map((m) => Track(
            id: m['track_id'] as String,
            title: m['title'] as String,
            artist: m['artist'] as String,
            duration: m['duration'] as int?,
          )).toList();
    });
  }

  Future<Map<String, String>> getDownloadedFilePaths() async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final maps = await db.query('downloaded_tracks');
      return {
        for (var m in maps) m['track_id'] as String: m['file_path'] as String
      };
    });
  }

  Future<bool> isTrackDownloaded(String trackId) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final res = await db.query('downloaded_tracks',
          where: 'track_id = ?', whereArgs: [trackId]);
      return res.isNotEmpty;
    });
  }

  /// Inserts lightweight metadata for a track that is not yet downloaded,
  /// used by playlist track handling to join against `downloaded_tracks`.
  Future<void> ensureTrackMetadata(Track track) async {
    final db = await _db.database;
    await db.insert('downloaded_tracks', {
      'track_id': track.id,
      'file_path': '',
      'title': track.title,
      'artist': track.artist,
      'duration': track.duration,
      'downloaded_at': null,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
}