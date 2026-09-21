import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/usecases/delete_downloaded_track_use_case.dart';

import '../helpers/mocks.mocks.dart';

void main() {
  late MockTrackRepository repository;
  late DeleteDownloadedTrackUseCase useCase;

  setUp(() {
    repository = MockTrackRepository();
    useCase = DeleteDownloadedTrackUseCase(repository: repository);
  });

  test('removes downloaded track from repository', () async {
    when(repository.removeDownloadedTrack('mb1')).thenAnswer((_) async {});

    await useCase.execute('mb1', '/nonexistent/mb1.mp3');

    verify(repository.removeDownloadedTrack('mb1')).called(1);
  });
}