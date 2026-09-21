import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/repositories/artist_repository.dart';
import 'package:spotifree/models/album.dart';
import 'package:spotifree/models/artist.dart';
import 'package:spotifree/models/track.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockArtistsService api;
  late MockOfflineStorage storage;
  late ArtistRepository repository;

  setUp(() {
    api = MockArtistsService();
    storage = MockOfflineStorage();
    repository = ArtistRepository(api: api, storage: storage);
  });

  group('getArtist', () {
    test('remote maps api artist', () async {
      when(api.getArtist('mb1')).thenAnswer((_) async => artistJson());

      final result = await repository.getArtist('mb1', source: DataSource.remote);

      expect(result, isA<Artist>());
      expect(result.id, 'mbid-artist-1');
    });

    test('local finds artist by id', () async {
      when(storage.getLikedArtists())
          .thenAnswer((_) async => [artist()]);

      final result =
          await repository.getArtist('mbid-artist-1', source: DataSource.local);

      expect(result.name, 'Test Artist');
    });
  });

  group('getArtistAlbums', () {
    test('remote returns albums list', () async {
      when(api.getArtistAlbums('mb1', limit: 20, offset: 0))
          .thenAnswer((_) async => {'data': [album()]});

      final result = await repository.getArtistAlbums('mb1',
          source: DataSource.remote);

      expect(result, hasLength(1));
      expect(result.first, isA<Album>());
    });

    test('local returns empty list', () async {
      final result = await repository.getArtistAlbums('mb1',
          source: DataSource.local);
      expect(result, isEmpty);
    });
  });

  group('getArtistTracks', () {
    test('remote returns tracks list', () async {
      when(api.getArtistTracks('mb1', limit: 20, offset: 0))
          .thenAnswer((_) async => {'data': [track()]});

      final result = await repository.getArtistTracks('mb1',
          source: DataSource.remote);

      expect(result, hasLength(1));
      expect(result.first, isA<Track>());
    });

    test('local returns empty list', () async {
      final result = await repository.getArtistTracks('mb1',
          source: DataSource.local);
      expect(result, isEmpty);
    });
  });
}