import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/repositories/favorites_repository.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockFavoritesService api;
  late MockOfflineStorage storage;
  late FavoritesRepository repository;

  setUp(() {
    api = MockFavoritesService();
    storage = MockOfflineStorage();
    repository = FavoritesRepository(api: api, storage: storage);
  });

  group('getLikedTracks', () {
    test('remote syncs items to storage', () async {
      final items = [
        {'id': 'fav1', 'entity': track()},
      ];
      when(api.getLikedTracks()).thenAnswer((_) async => items);

      final result =
          await repository.getLikedTracks(source: DataSource.remote);

      expect(result, items);
      verify(storage.addLikedTrack('fav1', any)).called(1);
    });

    test('local reads from storage', () async {
      when(storage.getLikedTracks()).thenAnswer((_) async => [
            {'id': 'fav1', 'entity': track()},
          ]);

      final result =
          await repository.getLikedTracks(source: DataSource.local);

      expect(result, hasLength(1));
    });
  });

  group('like/unlike track', () {
    test('likeTrack returns id from api', () async {
      when(api.likeTrack('mb1')).thenAnswer((_) async => {'id': 'fav1'});

      final result = await repository.likeTrack('mb1');
      expect(result, 'fav1');
    });

    test('unlikeTrack calls api and removes from storage', () async {
      when(api.unlikeTrack('fav1')).thenAnswer((_) async {});

      await repository.unlikeTrack('fav1');

      verify(storage.removeLikedTrack('fav1')).called(1);
    });
  });

  group('track state queries', () {
    test('isTrackLiked delegates to storage', () async {
      when(storage.isTrackLiked('mb1')).thenAnswer((_) async => true);
      expect(await repository.isTrackLiked('mb1'), isTrue);
    });

    test('getFavoriteIdForTrack delegates to storage', () async {
      when(storage.getFavoriteIdForTrack('mb1'))
          .thenAnswer((_) async => 'fav1');
      expect(await repository.getFavoriteIdForTrack('mb1'), 'fav1');
    });
  });

  group('liked albums', () {
    test('remote syncs albums to storage', () async {
      when(api.getLikedAlbums()).thenAnswer((_) async => [
            {'id': 'fav1', 'entity': album()},
          ]);

      final result =
          await repository.getLikedAlbums(source: DataSource.remote);

      expect(result, hasLength(1));
      verify(storage.addLikedAlbum('fav1', any)).called(1);
    });

    test('local maps storage albums with empty id', () async {
      when(storage.getLikedAlbums()).thenAnswer((_) async => [album()]);

      final result =
          await repository.getLikedAlbums(source: DataSource.local);

      expect(result, hasLength(1));
      expect(result.first['id'], '');
    });
  });

  group('liked artists', () {
    test('remote syncs artists to storage', () async {
      when(api.getLikedArtists()).thenAnswer((_) async => [
            {'id': 'fav1', 'entity': artist()},
          ]);

      final result =
          await repository.getLikedArtists(source: DataSource.remote);

      expect(result, hasLength(1));
      verify(storage.addLikedArtist('fav1', any)).called(1);
    });
  });

  group('album tracks', () {
    test('saveLikedAlbumTracks delegates to storage', () async {
      when(storage.saveLikedAlbumTracks('mb1', any)).thenAnswer((_) async {});
      await repository.saveLikedAlbumTracks('mb1', [track()]);
      verify(storage.saveLikedAlbumTracks('mb1', any)).called(1);
    });

    test('getLikedAlbumTracks delegates to storage', () async {
      when(storage.getLikedAlbumTracks('mb1'))
          .thenAnswer((_) async => [track()]);
      final result = await repository.getLikedAlbumTracks('mb1');
      expect(result, hasLength(1));
    });
  });
}