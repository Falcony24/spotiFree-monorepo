import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:spotifree/data/services/offline_storage.dart';
import 'package:spotifree/data/services/sync_service.dart';
import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/models/track.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late OfflineStorage storage;
  late MockFavoritesService favoritesService;
  late MockPlaylistsService playlistsService;
  late MockAlbumsService albumsService;

  SyncService buildService({bool Function()? isOfflineMode}) {
    final service = SyncService(
      storage: storage,
      favoritesService: favoritesService,
      playlistsService: playlistsService,
      albumsService: albumsService,
      backoffBase: Duration.zero,
    );
    service.isOfflineMode = isOfflineMode;
    return service;
  }

  setUp(() async {
    storage = OfflineStorage.withFactory(
      databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    favoritesService = MockFavoritesService();
    playlistsService = MockPlaylistsService();
    albumsService = MockAlbumsService();
    await storage.clearAll();
  });

  group('push local changes', () {
    test('liked_track add replays likeTrack and removes queue item', () async {
      await storage.addToSyncQueue('liked_track', 'add', 'mb-track-1');
      when(favoritesService.likeTrack('mb-track-1'))
          .thenAnswer((_) async => {'id': 'fav1'});

      await buildService().syncAll();

      verify(favoritesService.likeTrack('mb-track-1')).called(1);
      expect(await storage.getPendingSyncItems(), isEmpty);
    });

    test('liked_track remove resolves favorite id and unlikes', () async {
      await storage.addLikedTrack('fav1', track(id: 'mb-track-1'));
      await storage.addToSyncQueue('liked_track', 'remove', 'mb-track-1');
      when(favoritesService.unlikeTrack('fav1')).thenAnswer((_) async {});

      await buildService().syncAll();

      verify(favoritesService.unlikeTrack('fav1')).called(1);
      expect(await storage.getPendingSyncItems(), isEmpty);
    });

    test('liked_album and liked_artist adds replay like', () async {
      await storage.addToSyncQueue('liked_album', 'add', 'mb-album-1');
      await storage.addToSyncQueue('liked_artist', 'add', 'mb-artist-1');
      when(favoritesService.likeAlbum('mb-album-1'))
          .thenAnswer((_) async => {'id': 'favA'});
      when(favoritesService.likeArtist('mb-artist-1'))
          .thenAnswer((_) async => {'id': 'favB'});

      await buildService().syncAll();

      verify(favoritesService.likeAlbum('mb-album-1')).called(1);
      verify(favoritesService.likeArtist('mb-artist-1')).called(1);
      expect(await storage.getPendingSyncItems(), isEmpty);
    });

    test('playlist create re-keys local id to server id', () async {
      await storage.insertPlaylist(playlist(id: 'local_123', name: 'My List'));
      await storage.addToSyncQueue(
        'playlist',
        'create',
        'local_123',
        payload: '{"name":"My List","description":null,"is_public":false}',
      );
      when(playlistsService.createPlaylist('My List',
              description: null, isPublic: false))
          .thenAnswer((_) async => playlist(id: 'server_1', name: 'My List'));

      await buildService().syncAll();

      final playlists = await storage.getAllPlaylists();
      expect(playlists.map((p) => p.id), contains('server_1'));
      expect(playlists.map((p) => p.id), isNot(contains('local_123')));
      expect(await storage.getPendingSyncItems(), isEmpty);
    });

    test('playlist delete of local id only removes locally', () async {
      await storage.insertPlaylist(playlist(id: 'local_456'));
      await storage.addToSyncQueue('playlist', 'delete', 'local_456');

      await buildService().syncAll();

      verifyNever(playlistsService.deletePlaylist(any));
      expect(await storage.getAllPlaylists(), isEmpty);
      expect(await storage.getPendingSyncItems(), isEmpty);
    });

    test('failed item stays queued while others succeed', () async {
      await storage.addToSyncQueue('liked_track', 'add', 'mb-bad');
      await storage.addToSyncQueue('liked_track', 'add', 'mb-good');
      when(favoritesService.likeTrack('mb-bad')).thenThrow(Exception('boom'));
      when(favoritesService.likeTrack('mb-good'))
          .thenAnswer((_) async => {'id': 'favGood'});

      await buildService().syncAll();

      final pending = await storage.getPendingSyncItems();
      expect(pending.map((p) => p['entity_id']), contains('mb-bad'));
      expect(pending.map((p) => p['entity_id']), isNot(contains('mb-good')));
    });

    test('failed item records attempts and error', () async {
      await storage.addToSyncQueue('liked_track', 'add', 'mb-bad');
      when(favoritesService.likeTrack('mb-bad'))
          .thenThrow(Exception('server exploded'));

      await buildService().syncAll();

      final pending = await storage.getPendingSyncItems();
      expect(pending, hasLength(1));
      expect(pending.first['attempts'], 1);
      expect(pending.first['last_error'], contains('server exploded'));
      expect(pending.first['last_attempt_at'], isNotNull);
    });

    test('backoff skips recently failed items', () async {
      await storage.addToSyncQueue('liked_track', 'add', 'mb-bad');
      when(favoritesService.likeTrack('mb-bad')).thenThrow(Exception('boom'));

      final service = buildService();
      await service.syncAll();
      // Second sync immediately after: backoff not yet elapsed (uses the
      // real 30s backoff base on a fresh service), so no second attempt.
      final backoffService = SyncService(
        storage: storage,
        favoritesService: favoritesService,
        playlistsService: playlistsService,
        albumsService: albumsService,
      );
      await backoffService.syncAll();

      verify(favoritesService.likeTrack('mb-bad')).called(1);
    });

    test('item is quarantined after maxAttempts and not retried', () async {
      await storage.addToSyncQueue('liked_track', 'add', 'mb-bad');
      when(favoritesService.likeTrack('mb-bad')).thenThrow(Exception('boom'));

      final service = buildService();
      for (var i = 0; i < SyncService.maxAttempts; i++) {
        await service.syncAll();
      }

      expect(service.failedItemCount, 1);

      // Further syncs skip the quarantined item entirely.
      clearInteractions(favoritesService);
      await service.syncAll();
      verifyNever(favoritesService.likeTrack(any));
    });

    test('retryFailedItems resets attempts and replays successfully',
        () async {
      await storage.addToSyncQueue('liked_track', 'add', 'mb-flaky');
      when(favoritesService.likeTrack('mb-flaky'))
          .thenThrow(Exception('boom'));

      final service = buildService();
      await service.syncAll();

      when(favoritesService.likeTrack('mb-flaky'))
          .thenAnswer((_) async => {'id': 'fav-ok'});
      await service.retryFailedItems();

      expect(await storage.getPendingSyncItems(), isEmpty);
      expect(service.failedItemCount, 0);
    });
  });

  group('pull remote data', () {
    test('writes liked tracks/albums/artists into storage', () async {
      when(favoritesService.getLikedTracks()).thenAnswer((_) async => [
            {'id': 'fav1', 'entity': track(id: 'mb-track-1')},
          ]);
      when(favoritesService.getLikedAlbums()).thenAnswer((_) async => [
            {'id': 'fav2', 'entity': album(id: 'mb-album-1')},
          ]);
      when(favoritesService.getLikedArtists()).thenAnswer((_) async => [
            {'id': 'fav3', 'entity': artist(id: 'mb-artist-1')},
          ]);
      when(playlistsService.getPlaylists(limit: 1000))
          .thenAnswer((_) async => {'data': <Playlist>[], 'total': 0});

      await buildService().syncAll();

      expect(await storage.isTrackLiked('mb-track-1'), isTrue);
      expect(await storage.isAlbumLiked('mb-album-1'), isTrue);
      expect(await storage.isArtistLiked('mb-artist-1'), isTrue);
    });

    test('liked album also fetches and saves its tracks', () async {
      when(favoritesService.getLikedTracks())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(favoritesService.getLikedAlbums()).thenAnswer((_) async => [
            {'id': 'fav2', 'entity': album(id: 'mb-album-1')},
          ]);
      when(favoritesService.getLikedArtists())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(albumsService.getAlbumTracks('mb-album-1'))
          .thenAnswer((_) async => [track(id: 'mb-track-1')]);
      when(playlistsService.getPlaylists(limit: 1000))
          .thenAnswer((_) async => {'data': <Playlist>[], 'total': 0});

      await buildService().syncAll();

      final tracks = await storage.getLikedAlbumTracks('mb-album-1');
      expect(tracks.map((t) => t.id), contains('mb-track-1'));
    });

    test('album track fetch failure is swallowed and non-fatal', () async {
      when(favoritesService.getLikedTracks())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(favoritesService.getLikedAlbums()).thenAnswer((_) async => [
            {'id': 'fav2', 'entity': album(id: 'mb-album-1')},
          ]);
      when(favoritesService.getLikedArtists())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(albumsService.getAlbumTracks('mb-album-1'))
          .thenThrow(Exception('album tracks failed'));
      when(playlistsService.getPlaylists(limit: 1000))
          .thenAnswer((_) async => {'data': <Playlist>[], 'total': 0});

      await buildService().syncAll();

      expect(await storage.isAlbumLiked('mb-album-1'), isTrue);
    });

    test('playlist detail is fetched and tracks saved', () async {
      when(favoritesService.getLikedTracks())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(favoritesService.getLikedAlbums())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(favoritesService.getLikedArtists())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(playlistsService.getPlaylists(limit: 1000))
          .thenAnswer((_) async => {
                'data': [playlist(id: 'p1', name: 'My Playlist')],
                'total': 1,
              });
      when(playlistsService.getPlaylistDetail('p1'))
          .thenAnswer((_) async => {
                'playlist': playlist(id: 'p1'),
                'tracks': [track(id: 'mb-track-1')],
              });

      await buildService().syncAll();

      final tracks = await storage.getPlaylistTracks('p1');
      expect(tracks.map((t) => t.id), contains('mb-track-1'));
    });
  });

  group('playlist last-write-wins', () {
    final now = DateTime.now();
    final older = now.subtract(const Duration(hours: 2));
    final newer = now.subtract(const Duration(hours: 1));

    void stubFavorites() {
      when(favoritesService.getLikedTracks())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(favoritesService.getLikedAlbums())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(favoritesService.getLikedArtists())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
    }

    test('server newer than local — server state wins', () async {
      await storage.insertPlaylist(
          playlist(id: 'p1', name: 'Old', updatedAt: older));
      stubFavorites();
      when(playlistsService.getPlaylists(limit: 1000)).thenAnswer((_) async =>
          {'data': [playlist(id: 'p1', name: 'New', updatedAt: newer)]});
      when(playlistsService.getPlaylistDetail('p1')).thenAnswer(
          (_) async => {'playlist': playlist(id: 'p1'), 'tracks': <Track>[]});

      await buildService().syncAll();

      final row = await storage.getPlaylistRow('p1');
      expect(row!['name'], 'New');
      expect(row['server_updated_at'], newer.millisecondsSinceEpoch);
    });

    test('local newer than server — local kept, snapshot enqueued', () async {
      await storage.insertPlaylist(
          playlist(id: 'p1', name: 'Local', updatedAt: newer));
      stubFavorites();
      when(playlistsService.getPlaylists(limit: 1000)).thenAnswer((_) async =>
          {'data': [playlist(id: 'p1', name: 'Server', updatedAt: older)]});

      await buildService().syncAll();

      final row = await storage.getPlaylistRow('p1');
      expect(row!['name'], 'Local');
      final queue = await storage.getPendingSyncItems();
      expect(queue, hasLength(1));
      expect(queue.first['action'], 'update');
      expect(queue.first['entity_id'], 'p1');
    });

    test('pending local change is never overwritten by pull', () async {
      await storage.insertPlaylist(playlist(id: 'p1', name: 'Original'));
      await storage.updatePlaylistLocal('p1', name: 'Local Edit');
      stubFavorites();
      when(playlistsService.getPlaylists(limit: 1000)).thenAnswer((_) async =>
          {'data': [playlist(id: 'p1', name: 'Server', updatedAt: newer)]});

      // Give the queued update a failing service so it stays pending.
      when(playlistsService.updatePlaylist('p1',
              name: 'Local Edit', description: null, isPublic: false))
          .thenThrow(Exception('offline-ish'));

      await buildService().syncAll();

      final row = await storage.getPlaylistRow('p1');
      expect(row!['name'], 'Local Edit');
    });

    test('push replays playlist update snapshot as metadata + track diff',
        () async {
      await storage.insertPlaylist(playlist(id: 'p1', name: 'P1'));
      await storage.savePlaylistTracks('p1', [track(id: 't-a'), track(id: 't-c')]);
      await storage.updatePlaylistLocal('p1',
          name: 'Renamed', trackIds: ['t-a', 't-b']);

      when(playlistsService.updatePlaylist('p1',
              name: 'Renamed', description: null, isPublic: false))
          .thenAnswer((_) async => playlist(id: 'p1', name: 'Renamed',
              updatedAt: newer));
      when(playlistsService.getPlaylistDetail('p1')).thenAnswer((_) async =>
          {'playlist': playlist(id: 'p1'), 'tracks': [track(id: 't-a'), track(id: 't-c')]});
      when(playlistsService.removeTrackFromPlaylist('p1', 't-c'))
          .thenAnswer((_) async {});
      when(playlistsService.addTrackToPlaylist('p1', 't-b'))
          .thenAnswer((_) async {});
      when(playlistsService.reorderPlaylistTracks('p1', any))
          .thenAnswer((_) async {});
      stubFavorites();
      // Pull phase returns the converged playlist with the server's stamp.
      when(playlistsService.getPlaylists(limit: 1000)).thenAnswer((_) async =>
          {'data': [playlist(id: 'p1', name: 'Renamed', updatedAt: newer)]});

      await buildService().syncAll();

      verify(playlistsService.updatePlaylist('p1',
          name: 'Renamed', description: null, isPublic: false));
      verify(playlistsService.removeTrackFromPlaylist('p1', 't-c'));
      verify(playlistsService.addTrackToPlaylist('p1', 't-b'));
      verify(playlistsService.reorderPlaylistTracks('p1', any));
      // Queue fully consumed — the only remaining state is server-seen local.
      expect(await storage.getPendingSyncItems(), isEmpty);
      final row = await storage.getPlaylistRow('p1');
      expect(row!['server_updated_at'], newer.millisecondsSinceEpoch);
    });

    test('repeated offline edits keep only the latest snapshot', () async {
      await storage.insertPlaylist(playlist(id: 'p1', name: 'P1'));
      await storage.updatePlaylistLocal('p1', name: 'Edit 1');
      await storage.updatePlaylistLocal('p1', name: 'Edit 2');

      final queue = await storage.getPendingSyncItems();
      expect(queue, hasLength(1));
      expect(queue.first['payload'], contains('Edit 2'));
    });

    test('delete supersedes queued update snapshots', () async {
      await storage.insertPlaylist(playlist(id: 'p1', name: 'P1'));
      await storage.updatePlaylistLocal('p1', name: 'Edit');
      await storage.markPlaylistAsDeleted('p1');

      final queue = await storage.getPendingSyncItems();
      expect(queue, hasLength(1));
      expect(queue.first['action'], 'delete');
    });
  });

  group('syncAll orchestration', () {
    test('skips everything when offline mode is on', () async {
      await storage.addToSyncQueue('liked_track', 'add', 'mb-track-1');

      await buildService(isOfflineMode: () => true).syncAll();

      verifyNever(favoritesService.likeTrack(any));
      verifyNever(favoritesService.getLikedTracks());
      expect(await storage.getPendingSyncItems(), hasLength(1));
    });

    test('pushes before pulling', () async {
      await storage.addToSyncQueue('liked_track', 'add', 'mb-track-1');
      when(favoritesService.likeTrack('mb-track-1'))
          .thenAnswer((_) async => {'id': 'fav1'});
      when(favoritesService.getLikedTracks())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(favoritesService.getLikedAlbums())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(favoritesService.getLikedArtists())
          .thenAnswer((_) async => <Map<String, dynamic>>[]);
      when(playlistsService.getPlaylists(limit: 1000))
          .thenAnswer((_) async => {'data': <Playlist>[], 'total': 0});

      await buildService().syncAll();

      verifyInOrder([
        favoritesService.likeTrack('mb-track-1'),
        favoritesService.getLikedTracks(),
      ]);
    });
  });
}