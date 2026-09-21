import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/usecases/manage_playlist_use_case.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockIPlaylistRepository repository;
  late MockModeProvider modeProvider;
  late ManagePlaylistUseCase useCase;

  setUp(() {
    repository = MockIPlaylistRepository();
    modeProvider = MockModeProvider();
    useCase =
        ManagePlaylistUseCase(repository: repository, modeProvider: modeProvider);
  });

  test('createPlaylist delegates with arguments', () async {
    when(repository.createPlaylist('name', description: 'desc', isPublic: true))
        .thenAnswer((_) async => playlist());

    final result =
        await useCase.createPlaylist('name', description: 'desc', isPublic: true);

    expect(result.id, 'guid-playlist-1');
    verify(repository.createPlaylist('name', description: 'desc', isPublic: true))
        .called(1);
  });

  test('deletePlaylist delegates', () async {
    when(repository.deletePlaylist('p1')).thenAnswer((_) async {});
    await useCase.deletePlaylist('p1');
    verify(repository.deletePlaylist('p1')).called(1);
  });

  test('addTrackToPlaylist delegates', () async {
    when(repository.addTrackToPlaylist('p1', 'mb1')).thenAnswer((_) async {});
    await useCase.addTrackToPlaylist('p1', 'mb1');
    verify(repository.addTrackToPlaylist('p1', 'mb1')).called(1);
  });

  test('removeTrackFromPlaylist delegates', () async {
    when(repository.removeTrackFromPlaylist('p1', 'mb1')).thenAnswer((_) async {});
    await useCase.removeTrackFromPlaylist('p1', 'mb1');
    verify(repository.removeTrackFromPlaylist('p1', 'mb1')).called(1);
  });
}