import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/usecases/get_albums_use_case.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockIAlbumRepository repository;
  late MockModeProvider modeProvider;
  late GetAlbumsUseCase useCase;

  setUp(() {
    repository = MockIAlbumRepository();
    modeProvider = MockModeProvider();
    useCase = GetAlbumsUseCase(repository: repository, modeProvider: modeProvider);
  });

  test('online uses remote source', () async {
    when(modeProvider.isOfflineMode).thenReturn(false);
    when(repository.getAlbums(
            source: DataSource.remote,
            limit: 20,
            offset: 0,
            forceRefresh: false))
        .thenAnswer((_) async => [album()]);

    final result = await useCase.execute();

    expect(result, hasLength(1));
    verify(repository.getAlbums(source: DataSource.remote)).called(1);
  });

  test('offline uses local source', () async {
    when(modeProvider.isOfflineMode).thenReturn(true);
    when(repository.getAlbums(source: DataSource.local)).thenAnswer((_) async => [album()]);

    final result = await useCase.execute();

    expect(result, hasLength(1));
    verify(repository.getAlbums(source: DataSource.local)).called(1);
  });

  test('falls back to local on remote failure', () async {
    when(modeProvider.isOfflineMode).thenReturn(false);
    when(repository.getAlbums(source: DataSource.remote)).thenThrow(Exception());
    when(repository.getAlbums(source: DataSource.local)).thenAnswer((_) async => [album()]);

    final result = await useCase.execute();

    expect(result, hasLength(1));
    verify(repository.getAlbums(source: DataSource.local)).called(1);
  });

  test('rethrows in offline mode on failure', () async {
    when(modeProvider.isOfflineMode).thenReturn(true);
    when(repository.getAlbums(source: DataSource.local)).thenThrow(Exception());

    expect(() => useCase.execute(), throwsException);
  });
}