import 'package:spotifree/data/daos/app_database.dart';
import 'package:spotifree/models/track.dart';

class LikedAlbumTracksDao {
  final AppDatabase _db;

  LikedAlbumTracksDao(this._db);

  Future<void> saveLikedAlbumTracks(String albumId, List<Track> tracks) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete('liked_album_tracks',
          where: 'album_id = ?', whereArgs: [albumId]);
      for (int i = 0; i < tracks.length; i++) {
        final track = tracks[i];
        await db.insert('liked_album_tracks', {
          'album_id': albumId,
          'track_id': track.id,
          'title': track.title,
          'artist': track.artist,
          'duration': track.duration,
          'position': i,
        });
      }
    });
  }

  Future<List<Track>> getLikedAlbumTracks(String albumId) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final result = await db.query(
        'liked_album_tracks',
        where: 'album_id = ?',
        whereArgs: [albumId],
        orderBy: 'position ASC',
      );
      return result.map((row) => Track(
            id: row['track_id'] as String,
            title: row['title'] as String,
            artist: row['artist'] as String,
            duration: row['duration'] as int?,
          )).toList();
    });
  }

  Future<void> removeLikedAlbumTracks(String albumId) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete('liked_album_tracks',
          where: 'album_id = ?', whereArgs: [albumId]);
    });
  }
}