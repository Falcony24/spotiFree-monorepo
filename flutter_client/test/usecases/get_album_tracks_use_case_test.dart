import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/usecases/get_album_tracks_use_case.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockIAlbumRepository repository;
  late MockModeProvider modeProvider;
  late GetAlbumTracksUseCase useCase;

  setUp(() {
    repository = MockIAlbumRepository();
    modeProvider = MockModeProvider();
    useCase =
        GetAlbumTracksUseCase(repository: repository, modeProvider: modeProvider);
  });

  test('online uses remote source', () async {
    when(modeProvider.isOfflineMode).thenReturn(false);
    when(repository.getAlbumTracks('mb1', source: DataSource.remote))
        .thenAnswer((_) async => [track()]);

    final result = await useCase.execute('mb1');

    expect(result, hasLength(1));
  });

  test('falls back to local on remote failure', () async {
    when(modeProvider.isOfflineMode).thenReturn(false);
    when(repository.getAlbumTracks('mb1', source: DataSource.remote))
        .thenThrow(Exception());
    when(repository.getAlbumTracks('mb1', source: DataSource.local))
        .thenAnswer((_) async => [track()]);

    await useCase.execute('mb1');

    verify(repository.getAlbumTracks('mb1', source: DataSource.local)).called(1);
  });
}