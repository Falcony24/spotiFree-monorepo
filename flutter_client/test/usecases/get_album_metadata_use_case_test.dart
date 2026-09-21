import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/usecases/get_album_metadata_use_case.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockIAlbumRepository repository;
  late MockModeProvider modeProvider;
  late GetAlbumMetadataUseCase useCase;

  setUp(() {
    repository = MockIAlbumRepository();
    modeProvider = MockModeProvider();
    useCase = GetAlbumMetadataUseCase(repository, modeProvider);
  });

  test('online uses remote source', () async {
    when(modeProvider.isOfflineMode).thenReturn(false);
    when(repository.getAlbum('mb1', source: DataSource.remote))
        .thenAnswer((_) async => album());

    final result = await useCase.execute('mb1');

    expect(result.id, 'mbid-album-1');
  });

  test('falls back to local on remote failure', () async {
    when(modeProvider.isOfflineMode).thenReturn(false);
    when(repository.getAlbum('mb1', source: DataSource.remote))
        .thenThrow(Exception());
    when(repository.getAlbum('mb1', source: DataSource.local))
        .thenAnswer((_) async => album());

    await useCase.execute('mb1');

    verify(repository.getAlbum('mb1', source: DataSource.local)).called(1);
  });
}