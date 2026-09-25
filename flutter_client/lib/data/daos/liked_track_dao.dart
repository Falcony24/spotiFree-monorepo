import 'package:sqflite/sqflite.dart';
import 'package:spotifree/data/daos/app_database.dart';
import 'package:spotifree/models/track.dart';

class LikedTrackDao {
  final AppDatabase _db;

  LikedTrackDao(this._db);

  Future<void> addLikedTrack(String favoriteId, Track track) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.insert('liked_tracks', {
        'favorite_id': favoriteId,
        'track_id': track.id,
        'title': track.title,
        'artist': track.artist,
        'duration': track.duration,
        'synced': 1,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> removeLikedTrack(String favoriteId) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete('liked_tracks',
          where: 'favorite_id = ?', whereArgs: [favoriteId]);
    });
  }

  Future<List<Map<String, dynamic>>> getLikedTracks() async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final maps = await db.query('liked_tracks');
      return maps.map((m) => {
            'id': m['favorite_id'] as String,
            'entity': Track(
              id: m['track_id'] as String,
              title: m['title'] as String,
              artist: m['artist'] as String,
              duration: m['duration'] as int?,
            ),
          }).toList();
    });
  }

  Future<bool> isTrackLiked(String trackId) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final res = await db.query('liked_tracks',
          where: 'track_id = ?', whereArgs: [trackId]);
      return res.isNotEmpty;
    });
  }

  Future<String?> getFavoriteIdForTrack(String trackId) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final res = await db.query('liked_tracks',
          where: 'track_id = ?', whereArgs: [trackId]);
      if (res.isNotEmpty) return res.first['favorite_id'] as String?;
      return null;
    });
  }
}