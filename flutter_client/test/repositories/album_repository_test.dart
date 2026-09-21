import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/repositories/album_repository.dart';
import 'package:spotifree/models/album.dart';
import 'package:spotifree/models/track.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockAlbumsService api;
  late MockOfflineStorage storage;
  late AlbumRepository repository;

  setUp(() {
    api = MockAlbumsService();
    storage = MockOfflineStorage();
    repository = AlbumRepository(api: api, storage: storage);
  });

  group('getAlbums', () {
    test('remote source maps api result to albums', () async {
      when(api.getAlbums(limit: 20, offset: 0)).thenAnswer((_) async => {
            'data': [
              albumJson(),
            ],
            'total': 1,
          });

      final result = await repository.getAlbums(source: DataSource.remote);

      expect(result, hasLength(1));
      expect(result.first, isA<Album>());
    });

    test('local source reads from storage', () async {
      when(storage.getLikedAlbums())
          .thenAnswer((_) async => [album()]);

      final result = await repository.getAlbums(source: DataSource.local);

      expect(result, hasLength(1));
    });
  });

  group('getAlbum', () {
    test('remote maps api album', () async {
      when(api.getAlbum('mb1')).thenAnswer((_) async => albumJson());

      final result = await repository.getAlbum('mb1', source: DataSource.remote);

      expect(result.id, 'mbid-album-1');
    });

    test('local finds album by id', () async {
      when(storage.getLikedAlbums())
          .thenAnswer((_) async => [album()]);

      final result =
          await repository.getAlbum('mbid-album-1', source: DataSource.local);

      expect(result.title, 'Test Album');
    });
  });

  group('getAlbumTracks', () {
    test('remote returns tracks and caches if album liked', () async {
      when(api.getAlbumTracks('mb1')).thenAnswer((_) async => [track()]);
      when(storage.isAlbumLiked('mb1')).thenAnswer((_) async => true);

      final result =
          await repository.getAlbumTracks('mb1', source: DataSource.remote);

      expect(result, hasLength(1));
      verify(storage.saveLikedAlbumTracks('mb1', any)).called(1);
    });

    test('remote does not cache if album not liked', () async {
      when(api.getAlbumTracks('mb1')).thenAnswer((_) async => [track()]);
      when(storage.isAlbumLiked('mb1')).thenAnswer((_) async => false);

      await repository.getAlbumTracks('mb1', source: DataSource.remote);

      verifyNever(storage.saveLikedAlbumTracks('mb1', any));
    });

    test('local reads liked tracks from storage', () async {
      when(storage.getLikedAlbumTracks('mb1'))
          .thenAnswer((_) async => [track()]);

      final result =
          await repository.getAlbumTracks('mb1', source: DataSource.local);

      expect(result.first, isA<Track>());
    });
  });
}