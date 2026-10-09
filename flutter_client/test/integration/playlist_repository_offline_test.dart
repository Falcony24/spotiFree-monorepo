import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:spotifree/data/repositories/playlist_repository.dart';
import 'package:spotifree/data/services/offline_storage.dart';
import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late OfflineStorage storage;
  late MockPlaylistsService api;
  late PlaylistRepository repository;

  setUp(() async {
    storage = OfflineStorage.withFactory(
      databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    api = MockPlaylistsService();
    repository = PlaylistRepository(api: api, storage: storage);
    await storage.clearAll();
  });

  test('offline create inserts locally with local id and enqueues create',
      () async {
    final playlist = await repository.createPlaylist('Offline Mix',
        description: 'desc', isPublic: true, source: DataSource.local);

    expect(playlist.id, startsWith('local_'));
    verifyNever(api.createPlaylist(any,
        description: anyNamed('description'), isPublic: anyNamed('isPublic')));

    final local = await storage.getAllPlaylists();
    expect(local, hasLength(1));
    expect(local.first.name, 'Offline Mix');

    final queue = await storage.getPendingSyncItems();
    expect(queue, hasLength(1));
    expect(queue.first['action'], 'create');
    expect(queue.first['payload'], contains('Offline Mix'));
  });

  test('offline delete marks deleted and enqueues delete', () async {
    await repository.createPlaylist('ToDelete', source: DataSource.local);
    final local = await storage.getAllPlaylists();
    final id = local.first.id;

    await repository.deletePlaylist(id, source: DataSource.local);

    expect(await storage.getAllPlaylists(), isEmpty);
    final queue = await storage.getPendingSyncItems();
    expect(queue.last['action'], 'delete');
  });

  test('offline add/remove track updates local list and enqueues snapshot',
      () async {
    final playlist =
        await repository.createPlaylist('Mix', source: DataSource.local);

    await repository.addTrackToPlaylist(playlist.id, 'mbid-1',
        source: DataSource.local);
    await repository.addTrackToPlaylist(playlist.id, 'mbid-2',
        source: DataSource.local);

    var tracks = await storage.getPlaylistTracks(playlist.id);
    expect(tracks.map((t) => t.id), ['mbid-1', 'mbid-2']);

    await repository.removeTrackFromPlaylist(playlist.id, 'mbid-1',
        source: DataSource.local);

    tracks = await storage.getPlaylistTracks(playlist.id);
    expect(tracks.map((t) => t.id), ['mbid-2']);

    verifyNever(api.addTrackToPlaylist(any, any));
    verifyNever(api.removeTrackFromPlaylist(any, any));
  });

  test('offline updatePlaylist mutates local metadata', () async {
    final playlist =
        await repository.createPlaylist('Old Name', source: DataSource.local);

    final updated = await repository.updatePlaylist(playlist.id,
        name: 'New Name', isPublic: true, source: DataSource.local);

    expect(updated.name, 'New Name');
    expect(updated.isPublic, isTrue);
    final row = await storage.getPlaylistRow(playlist.id);
    expect(row!['name'], 'New Name');
  });

  test('remote mutations call the API only', () async {
    when(api.updatePlaylist('p1',
            name: 'X', description: null, isPublic: null))
        .thenAnswer((_) async => _serverPlaylist());
    when(api.addTrackToPlaylist('p1', 'm1')).thenAnswer((_) async {});
    when(api.removeTrackFromPlaylist('p1', 'm1')).thenAnswer((_) async {});

    await repository.updatePlaylist('p1', name: 'X');
    await repository.addTrackToPlaylist('p1', 'm1');
    await repository.removeTrackFromPlaylist('p1', 'm1');

    expect(await storage.getPendingSyncItems(), isEmpty);
    verify(api.addTrackToPlaylist('p1', 'm1')).called(1);
    verify(api.removeTrackFromPlaylist('p1', 'm1')).called(1);
  });
}

Playlist _serverPlaylist() =>
    Playlist(id: 'p1', name: 'X', isPublic: false, userId: 0);
