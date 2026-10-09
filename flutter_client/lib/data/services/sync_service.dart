import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:spotifree/data/services/offline_storage.dart';
import 'package:spotifree/data/services/favorites_service.dart';
import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/data/services/playlists_service.dart';
import 'package:spotifree/data/services/albums_service.dart';

typedef ModeProviderGetter = bool Function();

class SyncService extends ChangeNotifier {
  /// Maximum replay attempts before an item is quarantined (no longer
  /// retried automatically, but kept for inspection/reset).
  static const int maxAttempts = 5;

  /// Base delay for the exponential backoff between attempts:
  /// backoffBase * 2^(attempts-1) after the previous failed attempt.
  final Duration backoffBase;

  bool _isSyncing = false;
  String? _lastSyncError;
  int _failedItemCount = 0;

  final OfflineStorage _storage;
  final FavoritesService _favoritesService;
  final PlaylistsService _playlistsService;
  final AlbumsService _albumsService;

  ModeProviderGetter? isOfflineMode;

  SyncService({
    OfflineStorage? storage,
    FavoritesService? favoritesService,
    PlaylistsService? playlistsService,
    AlbumsService? albumsService,
    this.backoffBase = const Duration(seconds: 30),
  }) : _storage = storage ?? OfflineStorage(),
       _favoritesService = favoritesService ?? FavoritesService(),
       _playlistsService = playlistsService ?? PlaylistsService(),
       _albumsService = albumsService ?? AlbumsService();

  bool get isSyncing => _isSyncing;
  String? get lastSyncError => _lastSyncError;

  /// Number of queue items quarantined after [maxAttempts] failures.
  int get failedItemCount => _failedItemCount;

  Future<void> syncAll() async {
    if (isOfflineMode != null && isOfflineMode!()) {
      debugPrint('Sync skipped — offline mode is on');
      return;
    }
    if (_isSyncing) {
      debugPrint('Sync skipped — already in progress');
      return;
    }
    _isSyncing = true;
    _lastSyncError = null;
    notifyListeners();
    try {
      await _pushLocalChanges();
      await _pullRemoteData();
    } finally {
      _failedItemCount =
          (await _storage.getFailedSyncItems(maxAttempts)).length;
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Resets attempts on all quarantined items and re-runs a sync.
  Future<void> retryFailedItems() async {
    final failed = await _storage.getFailedSyncItems(maxAttempts);
    for (final item in failed) {
      await _storage.resetSyncAttempts(item['id'] as int);
    }
    await syncAll();
  }

  Future<void> _pushLocalChanges() async {
    final pending = await _storage.getPendingSyncItems(
      maxAttempts: maxAttempts,
      backoffBase: backoffBase,
    );
    for (final item in pending) {
      try {
        final type = item['entity_type'] as String;
        final action = item['action'] as String;
        final entityId = item['entity_id'] as String?;
        final payload = item['payload'] as String?;

        switch (type) {
          case 'liked_track':
            if (action == 'add' && entityId != null) {
              await _favoritesService.likeTrack(entityId);
            } else if (action == 'remove' && entityId != null) {
              final favId = await _storage.getFavoriteIdForTrack(entityId);
              if (favId != null) await _favoritesService.unlikeTrack(favId);
            }
            break;
          case 'liked_album':
            if (action == 'add' && entityId != null) {
              await _favoritesService.likeAlbum(entityId);
            } else if (action == 'remove' && entityId != null) {
              final favId = await _storage.getFavoriteIdForAlbum(entityId);
              if (favId != null) await _favoritesService.unlikeAlbum(favId);
            }
            break;
          case 'liked_artist':
            if (action == 'add' && entityId != null) {
              await _favoritesService.likeArtist(entityId);
            } else if (action == 'remove' && entityId != null) {
              final favId = await _storage.getFavoriteIdForArtist(entityId);
              if (favId != null) await _favoritesService.unlikeArtist(favId);
            }
            break;
          case 'playlist':
            if (action == 'create') {
              final payloadMap = jsonDecode(payload!);
              final newPlaylist = await _playlistsService.createPlaylist(
                payloadMap['name'],
                description: payloadMap['description'],
                isPublic: payloadMap['is_public'],
              );
              final oldId = entityId!;
              final db = await _storage.database;
              await db.update('playlists', {'id': newPlaylist.id}, where: 'id = ?', whereArgs: [oldId]);
              await db.update('playlist_tracks', {'playlist_id': newPlaylist.id}, where: 'playlist_id = ?', whereArgs: [oldId]);
              // Re-key any snapshot updates queued after the local create so
              // they replay against the server id instead of being skipped.
              await db.update(
                'sync_queue',
                {'entity_id': newPlaylist.id},
                where: "entity_type = 'playlist' AND action = 'update' AND entity_id = ?",
                whereArgs: [oldId],
              );
            } else if (action == 'update') {
              await _replayPlaylistUpdate(entityId!, jsonDecode(payload!));
            } else if (action == 'delete') {
              final playlistId = entityId!;
              if (playlistId.isNotEmpty && !playlistId.startsWith('local_')) {
                await _playlistsService.deletePlaylist(playlistId);
              }
              await _storage.permanentlyDeletePlaylist(playlistId);
            }
            break;
        }
        await _storage.removeSyncItem(item['id']);
      } catch (e) {
        debugPrint('Sync error for ${item['entity_type']} ${item['action']}: $e');
        await _storage.recordSyncFailure(item['id'] as int, e.toString());
        _lastSyncError = e.toString();
      }
    }
  }

  /// Replays a locally-snapshotted playlist state: metadata via
  /// [PlaylistsService.updatePlaylist], then the track list as a diff of
  /// server state vs the snapshot, finishing with a reorder.
  Future<void> _replayPlaylistUpdate(
      String playlistId, Map<String, dynamic> payload) async {
    if (playlistId.startsWith('local_')) {
      // Playlist not yet created on the server; its 'create' queue entry
      // will establish the initial state — nothing to replay here.
      return;
    }

    final updated = await _playlistsService.updatePlaylist(
      playlistId,
      name: payload['name'],
      description: payload['description'],
      isPublic: payload['is_public'],
    );

    final desired = (payload['tracks'] as List?)?.cast<String>();
    if (desired != null) {
      final detail = await _playlistsService.getPlaylistDetail(playlistId);
      final currentTracks = (detail['tracks'] as List).cast<dynamic>();
      final current =
          currentTracks.map((t) => (t as dynamic).id as String).toList();

      for (final trackId in current.where((t) => !desired.contains(t))) {
        await _playlistsService.removeTrackFromPlaylist(playlistId, trackId);
      }
      for (final trackId in desired.where((t) => !current.contains(t))) {
        await _playlistsService.addTrackToPlaylist(playlistId, trackId);
      }
      if (!_listEquals(current.where(desired.contains).toList(), desired)) {
        await _playlistsService.reorderPlaylistTracks(
          playlistId,
          [
            for (var i = 0; i < desired.length; i++)
              {'track_mbid': desired[i], 'position': i},
          ],
        );
      }
    }

    final serverTs = updated.updatedAt?.millisecondsSinceEpoch;
    if (serverTs != null) {
      await _storage.alignTimestampsToServer(playlistId, serverTs);
    } else {
      await _storage.markServerSeen(playlistId, null);
    }
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Last-write-wins reconciliation for a single playlist seen during pull.
  ///
  /// - Local row missing → adopt server state.
  /// - Pending queue entry for this playlist → local edits win; only update
  ///   bookkeeping (synced/server_updated_at) so the row survives stale
  ///   deletion.
  /// - server_updated_at > local_updated_at → server wins (overwrite local).
  /// - local_updated_at > server_updated_at → local wins; enqueue a snapshot
  ///   so the next push converges the server.
  Future<void> _reconcilePlaylist(Playlist playlist) async {
    final serverTs = playlist.updatedAt?.millisecondsSinceEpoch;
    final row = await _storage.getPlaylistRow(playlist.id);

    if (row == null) {
      await _storage.insertPlaylist(playlist);
      final detail = await _playlistsService.getPlaylistDetail(playlist.id);
      await _storage.savePlaylistTracks(playlist.id, detail['tracks']);
      return;
    }

    if (await _storage.hasPendingPlaylistChange(playlist.id)) {
      await _storage.markServerSeen(playlist.id, serverTs);
      return;
    }

    final localTs = (row['local_updated_at'] as int?) ?? 0;
    if (serverTs != null && localTs > serverTs) {
      // Local is the last writer — schedule a push of the local state.
      await _storage.enqueuePlaylistSnapshot(playlist.id);
      await _storage.markServerSeen(playlist.id, serverTs);
      return;
    }

    // Server is newer (equal timestamps default to server as the source of
    // truth for this field set) — adopt server state.
    await _storage.insertPlaylist(playlist);
    final detail = await _playlistsService.getPlaylistDetail(playlist.id);
    await _storage.savePlaylistTracks(playlist.id, detail['tracks']);
  }

  Future<void> _pullRemoteData() async {
    try {
      await _storage.stageForSync('liked_tracks');
      await _storage.stageForSync('liked_albums');
      await _storage.stageForSync('liked_artists');
      await _storage.stageForSync('playlists');

      final likedTracks = await _favoritesService.getLikedTracks();
      final likedAlbums = await _favoritesService.getLikedAlbums();
      final likedArtists = await _favoritesService.getLikedArtists();
      final playlistsData = await _playlistsService.getPlaylists(limit: 1000);

      for (final item in likedTracks) {
        await _storage.addLikedTrack(item['id'], item['entity']);
      }
      for (final item in likedAlbums) {
        final album = item['entity'];
        await _storage.addLikedAlbum(item['id'], album);
        try {
          final tracks = await _albumsService.getAlbumTracks(album.id);
          await _storage.saveLikedAlbumTracks(album.id, tracks);
        } catch (e) {
          debugPrint('Nie udało się pobrać utworów albumu ${album.id} podczas synchronizacji: $e');
        }
      }
      for (final item in likedArtists) {
        await _storage.addLikedArtist(item['id'], item['entity']);
      }
      for (final raw in playlistsData['data']) {
        final playlist = raw is Playlist ? raw : Playlist.fromJson(raw);
        await _reconcilePlaylist(playlist);
      }

      await _storage.removeStaleAfterSync('liked_tracks', 'track_id');
      await _storage.removeStaleAfterSync('liked_albums', 'album_id');
      await _storage.removeStaleAfterSync('liked_artists', 'artist_id');
      await _storage.removeStaleAfterSync('playlists', 'id');
    } catch (e) {
      debugPrint('Pull remote data failed: $e');
      _lastSyncError = e.toString();
    }
  }
}