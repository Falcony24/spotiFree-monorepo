import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/usecases/get_artist_use_case.dart';
import 'package:spotifree/domain/usecases/get_artist_albums_use_case.dart';
import 'package:spotifree/domain/usecases/get_artist_tracks_use_case.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockIArtistRepository repository;
  late MockModeProvider modeProvider;

  setUp(() {
    repository = MockIArtistRepository();
    modeProvider = MockModeProvider();
  });

  group('GetArtistUseCase', () {
    late GetArtistUseCase useCase;

    setUp(() {
      useCase = GetArtistUseCase(repository: repository, modeProvider: modeProvider);
    });

    test('online uses remote source', () async {
      when(modeProvider.isOfflineMode).thenReturn(false);
      when(repository.getArtist('mb1', source: DataSource.remote))
          .thenAnswer((_) async => artist());

      final result = await useCase.execute('mb1');
      expect(result.name, 'Test Artist');
    });

    test('falls back to local on failure', () async {
      when(modeProvider.isOfflineMode).thenReturn(false);
      when(repository.getArtist('mb1', source: DataSource.remote))
          .thenThrow(Exception());
      when(repository.getArtist('mb1', source: DataSource.local))
          .thenAnswer((_) async => artist());

      await useCase.execute('mb1');
      verify(repository.getArtist('mb1', source: DataSource.local)).called(1);
    });
  });

  group('GetArtistAlbumsUseCase', () {
    late GetArtistAlbumsUseCase useCase;

    setUp(() {
      useCase = GetArtistAlbumsUseCase(repository: repository, modeProvider: modeProvider);
    });

    test('online passes limit/offset to remote', () async {
      when(modeProvider.isOfflineMode).thenReturn(false);
      when(repository.getArtistAlbums('mb1',
              source: DataSource.remote, limit: 10, offset: 5))
          .thenAnswer((_) async => [album()]);

      final result = await useCase.execute('mb1', limit: 10, offset: 5);

      expect(result, hasLength(1));
      verify(repository.getArtistAlbums('mb1',
              source: DataSource.remote, limit: 10, offset: 5))
          .called(1);
    });
  });

  group('GetArtistTracksUseCase', () {
    late GetArtistTracksUseCase useCase;

    setUp(() {
      useCase = GetArtistTracksUseCase(repository: repository, modeProvider: modeProvider);
    });

    test('offline uses local source', () async {
      when(modeProvider.isOfflineMode).thenReturn(true);
      when(repository.getArtistTracks('mb1', source: DataSource.local))
          .thenAnswer((_) async => [track()]);

      final result = await useCase.execute('mb1');

      expect(result, hasLength(1));
      verify(repository.getArtistTracks('mb1', source: DataSource.local))
          .called(1);
    });
  });
}