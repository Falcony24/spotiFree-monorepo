import 'dart:convert';

import 'package:spotifree/data/daos/app_database.dart';
import 'package:spotifree/data/daos/downloaded_tracks_dao.dart';
import 'package:spotifree/data/daos/sync_queue_dao.dart';
import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/models/track.dart';

class PlaylistDao {
  final AppDatabase _db;
  final DownloadedTracksDao _downloadedTracksDao;

  PlaylistDao(
    this._db, {
    required SyncQueueDao syncQueueDao,
    required DownloadedTracksDao downloadedTracksDao,
  }) : _downloadedTracksDao = downloadedTracksDao;

  /// Upserts server state. Preserves `local_updated_at` of an existing row
  /// so last-write-wins comparisons keep working; records the server-side
  /// `updated_at` into `server_updated_at`.
  Future<void> insertPlaylist(Playlist playlist) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      final existing = await db.query('playlists',
          columns: ['local_updated_at'],
          where: 'id = ?',
          whereArgs: [playlist.id]);
      final localUpdatedAt = existing.isNotEmpty
          ? existing.first['local_updated_at']
          : (playlist.updatedAt?.millisecondsSinceEpoch ??
              DateTime.now().millisecondsSinceEpoch);
      await db.rawInsert('''
        INSERT OR REPLACE INTO playlists
          (id, name, description, is_public, server_updated_at, local_updated_at, deleted, synced)
        VALUES (?, ?, ?, ?, ?, ?, 0, 1)
      ''', [
        playlist.id,
        playlist.name,
        playlist.description,
        playlist.isPublic ? 1 : 0,
        playlist.updatedAt?.millisecondsSinceEpoch,
        localUpdatedAt,
      ]);
    });
  }

  /// Raw row including sync timestamps — used by LWW conflict resolution.
  Future<Map<String, dynamic>?> getPlaylistRow(String id) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final rows = await db.query('playlists',
          where: 'id = ? AND deleted = 0', whereArgs: [id]);
      return rows.isEmpty ? null : rows.first;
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
      await db.update('playlists', {'deleted': 1, 'local_updated_at': DateTime.now().millisecondsSinceEpoch},
          where: 'id = ?', whereArgs: [id]);
      // A delete supersedes any queued snapshot updates for this playlist.
      await db.delete('sync_queue',
          where: "entity_type = 'playlist' AND action = 'update' AND entity_id = ?",
          whereArgs: [id]);
      await db.insert('sync_queue', {
        'entity_type': 'playlist',
        'action': 'delete',
        'entity_id': id,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    });
  }

  /// True when the playlist has an unsynced queue entry (create/delete/update).
  Future<bool> hasPendingPlaylistChange(String id) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final rows = await db.query(
        'sync_queue',
        columns: ['id'],
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['playlist', id],
        limit: 1,
      );
      return rows.isNotEmpty;
    });
  }

  /// Marks a locally-modified playlist as seen during pull without touching
  /// its local fields: keeps it from being stale-deleted and records the
  /// newest known server timestamp.
  Future<void> markServerSeen(String id, int? serverUpdatedAt) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.update(
        'playlists',
        {'synced': 1, 'server_updated_at': serverUpdatedAt},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  /// After a successful push replay, local state == server state, so both
  /// timestamps align to the server's `updated_at`.
  Future<void> alignTimestampsToServer(String id, int serverUpdatedAt) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      await db.update(
        'playlists',
        {
          'synced': 1,
          'server_updated_at': serverUpdatedAt,
          'local_updated_at': serverUpdatedAt,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  /// Applies a local (optimistic) playlist edit: metadata and/or track list,
  /// bumps `local_updated_at`, and enqueues a full-state snapshot for sync.
  Future<void> updatePlaylistLocal(
    String id, {
    String? name,
    String? description,
    bool? isPublic,
    List<String>? trackIds,
  }) async {
    await _db.synchronized(() async {
      final db = await _db.database;
      final now = DateTime.now().millisecondsSinceEpoch;

      final updates = <String, Object?>{
        'local_updated_at': now,
        'synced': 0,
      };
      if (name != null) updates['name'] = name;
      if (description != null) updates['description'] = description;
      if (isPublic != null) updates['is_public'] = isPublic ? 1 : 0;
      await db.update('playlists', updates, where: 'id = ?', whereArgs: [id]);

      if (trackIds != null) {
        await db.delete('playlist_tracks',
            where: 'playlist_id = ?', whereArgs: [id]);
        for (int i = 0; i < trackIds.length; i++) {
          await db.insert('playlist_tracks', {
            'playlist_id': id,
            'track_id': trackIds[i],
            'position': i,
          });
        }
      }

      await _enqueueSnapshotLocked(id);
    });
  }

  /// Enqueues (or refreshes) a full-state snapshot of the playlist so the
  /// next push replays the latest local state, not each individual edit.
  Future<void> enqueuePlaylistSnapshot(String id) async {
    await _db.synchronized(() async {
      await _enqueueSnapshotLocked(id);
    });
  }

  Future<void> _enqueueSnapshotLocked(String id) async {
    final db = await _db.database;
    final rows = await db.query('playlists',
        where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return;
    final row = rows.first;

    final trackRows = await db.query('playlist_tracks',
        columns: ['track_id'],
        where: 'playlist_id = ?',
        whereArgs: [id],
        orderBy: 'position ASC');

    // Replace any previously queued snapshot — only the latest state matters.
    await db.delete('sync_queue',
        where: "entity_type = 'playlist' AND action = 'update' AND entity_id = ?",
        whereArgs: [id]);

    await db.insert('sync_queue', {
      'entity_type': 'playlist',
      'action': 'update',
      'entity_id': id,
      'payload': jsonEncode({
        'name': row['name'],
        'description': row['description'],
        'is_public': row['is_public'] == 1,
        'tracks': trackRows.map((t) => t['track_id'] as String).toList(),
      }),
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Optimistic local create while offline: inserts with a `local_*` id and
  /// enqueues the create for the next push.
  Future<Playlist> createPlaylistLocal(String name,
      {String? description, bool isPublic = false}) async {
    return await _db.synchronized(() async {
      final db = await _db.database;
      final id = 'local_${DateTime.now().millisecondsSinceEpoch}';
      final now = DateTime.now().millisecondsSinceEpoch;
      await db.insert('playlists', {
        'id': id,
        'name': name,
        'description': description,
        'is_public': isPublic ? 1 : 0,
        'local_updated_at': now,
        'deleted': 0,
        'synced': 0,
      });
      await db.insert('sync_queue', {
        'entity_type': 'playlist',
        'action': 'create',
        'entity_id': id,
        'payload': jsonEncode({
          'name': name,
          'description': description,
          'is_public': isPublic,
        }),
        'created_at': now,
      });
      return Playlist(
          id: id, name: name, description: description, isPublic: isPublic, userId: 0);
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