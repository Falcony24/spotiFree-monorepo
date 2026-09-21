import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/repositories/playlist_repository.dart';
import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockPlaylistsService api;
  late MockOfflineStorage storage;
  late PlaylistRepository repository;

  setUp(() {
    api = MockPlaylistsService();
    storage = MockOfflineStorage();
    repository = PlaylistRepository(api: api, storage: storage);
  });

  group('getPlaylists', () {
    test('remote maps data and inserts to storage', () async {
      when(api.getPlaylists(limit: 20, offset: 0))
          .thenAnswer((_) async => {'data': [playlistJson()]});

      final result =
          await repository.getPlaylists(source: DataSource.remote);

      expect(result, hasLength(1));
      expect(result.first, isA<Playlist>());
      verify(storage.insertPlaylist(any)).called(1);
    });

    test('local reads from storage', () async {
      when(storage.getAllPlaylists())
          .thenAnswer((_) async => [playlist()]);

      final result =
          await repository.getPlaylists(source: DataSource.local);

      expect(result, hasLength(1));
    });
  });

  group('createPlaylist', () {
    test('creates via api and persists', () async {
      when(api.createPlaylist('name', description: null, isPublic: false))
          .thenAnswer((_) async => playlist());

      final result = await repository.createPlaylist('name');

      expect(result, isA<Playlist>());
      verify(storage.insertPlaylist(any)).called(1);
    });
  });

  group('deletePlaylist', () {
    test('deletes via api and storage', () async {
      when(api.deletePlaylist('p1')).thenAnswer((_) async {});

      await repository.deletePlaylist('p1');

      verify(storage.permanentlyDeletePlaylist('p1')).called(1);
    });
  });

  group('getPlaylistDetail', () {
    test('remote saves tracks to storage', () async {
      when(api.getPlaylistDetail('p1')).thenAnswer((_) async => {
            'playlist': playlist(),
            'tracks': [track()],
          });

      final result =
          await repository.getPlaylistDetail('p1', source: DataSource.remote);

      expect(result['tracks'], hasLength(1));
      verify(storage.savePlaylistTracks('p1', any)).called(1);
    });

    test('local reads tracks and playlist from storage', () async {
      when(storage.getPlaylistTracks('p1'))
          .thenAnswer((_) async => [track()]);
      when(storage.getAllPlaylists())
          .thenAnswer((_) async => [playlist(id: 'p1')]);

      final result =
          await repository.getPlaylistDetail('p1', source: DataSource.local);

      expect(result['playlist'], isA<Playlist>());
      expect(result['tracks'], hasLength(1));
    });
  });

  group('tracks modification', () {
    test('addTrackToPlaylist delegates to api', () async {
      when(api.addTrackToPlaylist('p1', 'mb1')).thenAnswer((_) async {});
      await repository.addTrackToPlaylist('p1', 'mb1');
      verify(api.addTrackToPlaylist('p1', 'mb1')).called(1);
    });

    test('removeTrackFromPlaylist delegates to api', () async {
      when(api.removeTrackFromPlaylist('p1', 'mb1')).thenAnswer((_) async {});
      await repository.removeTrackFromPlaylist('p1', 'mb1');
      verify(api.removeTrackFromPlaylist('p1', 'mb1')).called(1);
    });
  });
}