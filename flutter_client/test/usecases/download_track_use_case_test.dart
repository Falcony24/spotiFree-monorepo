import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/usecases/download_track_use_case.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockTrackRepository repository;
  late DownloadTrackUseCase useCase;

  setUp(() {
    repository = MockTrackRepository();
    useCase = DownloadTrackUseCase(repository: repository);
  });

  test('delegates to repository and returns file path', () async {
    when(repository.downloadTrack(any))
        .thenAnswer((_) async => '/tmp/mb1.mp3');

    final result = await useCase.execute(track());

    expect(result, '/tmp/mb1.mp3');
    verify(repository.downloadTrack(any)).called(1);
  });
}