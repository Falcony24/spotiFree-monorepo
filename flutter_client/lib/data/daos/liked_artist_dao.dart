import 'package:sqflite/sqflite.dart';
import 'package:spotifree/data/daos/app_database.dart';
import 'package:spotifree/models/artist.dart';

class LikedArtistDao {
  final AppDatabase _db;

  LikedArtistDao(this._db);

  Future<void> addLikedArtist(String favoriteId, Artist artist) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.insert('liked_artists', {
        'favorite_id': favoriteId,
        'artist_id': artist.id,
        'name': artist.name,
        'sort_name': artist.sortName,
        'synced': 1,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> removeLikedArtist(String artistId) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete('liked_artists',
          where: 'artist_id = ?', whereArgs: [artistId]);
    });
  }

  Future<List<Artist>> getLikedArtists() async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final maps = await db.query('liked_artists');
      return maps.map((m) => Artist(
            id: m['artist_id'] as String,
            name: m['name'] as String,
            sortName: m['sort_name'] as String?,
          )).toList();
    });
  }

  Future<String?> getFavoriteIdForArtist(String artistId) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final res = await db.query('liked_artists',
          where: 'artist_id = ?', whereArgs: [artistId]);
      if (res.isNotEmpty) return res.first['favorite_id'] as String?;
      return null;
    });
  }

  Future<dynamic> isArtistLiked(String artistId) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final res = await db.query('liked_artists',
          where: 'artist_id = ?', whereArgs: [artistId]);
      return res.isNotEmpty;
    });
  }
}