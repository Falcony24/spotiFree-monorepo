import 'package:sqflite/sqflite.dart';
import 'package:spotifree/data/daos/app_database.dart';
import 'package:spotifree/data/daos/downloaded_tracks_dao.dart';
import 'package:spotifree/data/daos/sync_queue_dao.dart';
import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/models/track.dart';

class PlaylistDao {
  final AppDatabase _db;
  final SyncQueueDao _syncQueueDao;
  final DownloadedTracksDao _downloadedTracksDao;

  PlaylistDao(
    this._db, {
    required SyncQueueDao syncQueueDao,
    required DownloadedTracksDao downloadedTracksDao,
  })  : _syncQueueDao = syncQueueDao,
        _downloadedTracksDao = downloadedTracksDao;

  Future<void> insertPlaylist(Playlist playlist) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.insert('playlists', {
        'id': playlist.id,
        'name': playlist.name,
        'description': playlist.description,
        'is_public': playlist.isPublic ? 1 : 0,
        'local_updated_at': DateTime.now().millisecondsSinceEpoch,
        'deleted': 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<List<Playlist>> getAllPlaylists() async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final maps = await db.query('playlists', where: 'deleted = 0');
      return maps.map((m) => Playlist(
            id: m['id'] as String,
            name: m['name'] as String,
            description: m['description'] as String?,
            isPublic: (m['is_public'] as int) == 1,
            userId: 0,
          )).toList();
    });
  }

  Future<void> markPlaylistAsDeleted(String id) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.update('playlists', {'deleted': 1},
          where: 'id = ?', whereArgs: [id]);
      await _syncQueueDao.addToSyncQueue('playlist', 'delete', id);
    });
  }

  Future<void> permanentlyDeletePlaylist(String id) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete('playlists', where: 'id = ?', whereArgs: [id]);
      await db.delete('playlist_tracks',
          where: 'playlist_id = ?', whereArgs: [id]);
    });
  }

  Future<void> savePlaylistTracks(String playlistId, List<Track> tracks) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.delete('playlist_tracks',
          where: 'playlist_id = ?', whereArgs: [playlistId]);
      for (int i = 0; i < tracks.length; i++) {
        await db.insert('playlist_tracks', {
          'playlist_id': playlistId,
          'track_id': tracks[i].id,
          'position': i,
        });
        await _downloadedTracksDao.ensureTrackMetadata(tracks[i]);
      }
    });
  }

  Future<List<Track>> getPlaylistTracks(String playlistId) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final result = await db.rawQuery('''
        SELECT t.track_id, t.title, t.artist, t.duration
        FROM downloaded_tracks t
        JOIN playlist_tracks pt ON t.track_id = pt.track_id
        WHERE pt.playlist_id = ?
        ORDER BY pt.position ASC
      ''', [playlistId]);
      return result.map((m) => Track(
            id: m['track_id'] as String,
            title: m['title'] as String,
            artist: m['artist'] as String,
            duration: m['duration'] as int?,
          )).toList();
    });
  }
}