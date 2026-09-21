import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/usecases/get_playlists_use_case.dart';
import 'package:spotifree/domain/usecases/get_playlist_tracks_use_case.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockIPlaylistRepository repository;
  late MockModeProvider modeProvider;

  setUp(() {
    repository = MockIPlaylistRepository();
    modeProvider = MockModeProvider();
  });

  group('GetPlaylistsUseCase', () {
    late GetPlaylistsUseCase useCase;

    setUp(() {
      useCase =
          GetPlaylistsUseCase(repository: repository, modeProvider: modeProvider);
    });

    test('online uses remote with refresh flag', () async {
      when(modeProvider.isOfflineMode).thenReturn(false);
      when(repository.getPlaylists(
              source: DataSource.remote, forceRefresh: true))
          .thenAnswer((_) async => [playlist()]);

      final result = await useCase.execute(refresh: true);

      expect(result, hasLength(1));
    });

    test('falls back to local on failure', () async {
      when(modeProvider.isOfflineMode).thenReturn(false);
      when(repository.getPlaylists(source: DataSource.remote))
          .thenThrow(Exception());
      when(repository.getPlaylists(source: DataSource.local))
          .thenAnswer((_) async => [playlist()]);

      await useCase.execute();

      verify(repository.getPlaylists(source: DataSource.local)).called(1);
    });
  });

  group('GetPlaylistTracksUseCase', () {
    late GetPlaylistTracksUseCase useCase;

    setUp(() {
      useCase = GetPlaylistTracksUseCase(
          repository: repository, modeProvider: modeProvider);
    });

    test('returns tracks from detail', () async {
      when(modeProvider.isOfflineMode).thenReturn(false);
      when(repository.getPlaylistDetail('p1', source: DataSource.remote))
          .thenAnswer((_) async => {
                'playlist': playlist(),
                'tracks': [track()],
              });

      final result = await useCase.execute('p1');

      expect(result, hasLength(1));
    });

    test('falls back to local on failure', () async {
      when(modeProvider.isOfflineMode).thenReturn(false);
      when(repository.getPlaylistDetail('p1', source: DataSource.remote))
          .thenThrow(Exception());
      when(repository.getPlaylistDetail('p1', source: DataSource.local))
          .thenAnswer((_) async => {
                'playlist': playlist(),
                'tracks': [track()],
              });

      final result = await useCase.execute('p1');

      expect(result, hasLength(1));
      verify(repository.getPlaylistDetail('p1', source: DataSource.local))
          .called(1);
    });
  });
}