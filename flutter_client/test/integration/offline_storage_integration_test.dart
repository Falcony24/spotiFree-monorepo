import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:spotifree/data/services/offline_storage.dart';
import 'package:spotifree/models/artist.dart';
import 'package:spotifree/models/track.dart';

import '../helpers/test_fixtures.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late OfflineStorage storage;

  setUp(() async {
    storage = OfflineStorage.withFactory(
      databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    await storage.clearAll();
  });

  group('sync queue', () {
    test('add, list in order, and remove', () async {
      await storage.addToSyncQueue('liked_track', 'add', 'mb1');
      await storage.addToSyncQueue('liked_album', 'remove', 'mb2');
      await storage.addToSyncQueue('liked_artist', 'add', 'mb3');

      final pending = await storage.getPendingSyncItems();

      expect(pending, hasLength(3));
      expect(pending[0]['entity_type'], 'liked_track');
      expect(pending[1]['entity_type'], 'liked_album');
      expect(pending[2]['entity_type'], 'liked_artist');

      await storage.removeSyncItem(pending[0]['id'] as int);

      final remaining = await storage.getPendingSyncItems();
      expect(remaining, hasLength(2));
    });

    test('preserves payload for create actions', () async {
      await storage.addToSyncQueue(
        'playlist',
        'create',
        'local_1',
        payload: '{"name":"x"}',
      );

      final pending = await storage.getPendingSyncItems();
      expect(pending.single['payload'], '{"name":"x"}');
    });
  });

  group('liked records', () {
    test('track round-trips through addLikedTrack/getLikedTracks', () async {
      await storage.addLikedTrack('fav1', track(id: 'mb1'));

      final tracks = await storage.getLikedTracks();
      expect(tracks, hasLength(1));
      expect(tracks.single['id'], 'fav1');
      expect((tracks.single['entity'] as Track).id, 'mb1');
      expect(await storage.isTrackLiked('mb1'), isTrue);
      expect(await storage.getFavoriteIdForTrack('mb1'), 'fav1');
    });

    test('removeLikedTrack deletes by favorite id', () async {
      await storage.addLikedTrack('fav1', track(id: 'mb1'));
      await storage.removeLikedTrack('fav1');

      expect(await storage.getLikedTracks(), isEmpty);
      expect(await storage.isTrackLiked('mb1'), isFalse);
    });

    test('artist round-trip', () async {
      await storage.addLikedArtist('favA', artist(id: 'mbArtist'));

      final artists = await storage.getLikedArtists();
      expect(artists, hasLength(1));
      expect(artists.single, isA<Artist>());
      expect(await storage.getFavoriteIdForArtist('mbArtist'), 'favA');
    });
  });

  group('sync staging and stale removal', () {
    test('stageForSync marks synced=0 then removeStaleAfterSync prunes', () async {
      await storage.addLikedTrack('fav1', track(id: 'mb1'));

      await storage.stageForSync('liked_tracks');
      await storage.removeStaleAfterSync('liked_tracks', 'track_id');

      expect(await storage.getLikedTracks(), isEmpty);
    });

    test('stale removal keeps rows with pending queue entries', () async {
      await storage.addLikedTrack('fav1', track(id: 'mb1'));
      await storage.addToSyncQueue('liked_track', 'add', 'mb1');

      await storage.stageForSync('liked_tracks');
      await storage.removeStaleAfterSync('liked_tracks', 'track_id');

      expect(await storage.getLikedTracks(), hasLength(1));
    });
  });

  group('liked album tracks', () {
    test('save and read back in position order', () async {
      final tracks = [
        track(id: 'a'),
        track(id: 'b'),
        track(id: 'c'),
      ];
      await storage.saveLikedAlbumTracks('alb1', tracks);

      final saved = await storage.getLikedAlbumTracks('alb1');
      expect(saved.map((t) => t.id).toList(), ['a', 'b', 'c']);
    });

    test('re-saving replaces existing tracks', () async {
      await storage.saveLikedAlbumTracks('alb1', [track(id: 'a')]);
      await storage.saveLikedAlbumTracks('alb1', [track(id: 'b')]);

      final saved = await storage.getLikedAlbumTracks('alb1');
      expect(saved.map((t) => t.id).toList(), ['b']);
    });
  });
}