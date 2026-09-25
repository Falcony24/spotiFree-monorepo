import 'package:sqflite/sqflite.dart';
import 'package:spotifree/data/daos/app_database.dart';
import 'package:spotifree/models/album.dart';

class LikedAlbumDao {
  final AppDatabase _db;

  LikedAlbumDao(this._db);

  Future<void> addLikedAlbum(String favoriteId, Album album) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.insert('liked_albums', {
        'favorite_id': favoriteId,
        'album_id': album.id,
        'title': album.title,
        'artist': album.artist,
        'synced': 1,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> removeLikedAlbum(String albumId) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete('liked_albums',
          where: 'album_id = ?', whereArgs: [albumId]);
    });
  }

  Future<List<Album>> getLikedAlbums() async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final maps = await db.query('liked_albums');
      return maps.map((m) => Album(
            id: m['album_id'] as String,
            title: m['title'] as String,
            artist: m['artist'] as String?,
          )).toList();
    });
  }

  Future<String?> getFavoriteIdForAlbum(String albumId) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final res = await db.query('liked_albums',
          where: 'album_id = ?', whereArgs: [albumId]);
      if (res.isNotEmpty) return res.first['favorite_id'] as String?;
      return null;
    });
  }

  Future<bool> isAlbumLiked(String albumId) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final res = await db.query('liked_albums',
          where: 'album_id = ?', whereArgs: [albumId]);
      return res.isNotEmpty;
    });
  }
}