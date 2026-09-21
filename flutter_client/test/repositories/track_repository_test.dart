import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/repositories/track_repository.dart';
import 'package:spotifree/models/track.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockTracksService api;
  late MockOfflineStorage storage;
  late TrackRepository repository;

  setUp(() {
    api = MockTracksService();
    storage = MockOfflineStorage();
    repository = TrackRepository(api: api, storage: storage);
  });

  test('getStreamUrl delegates to api', () async {
    when(api.getPresignedStreamUrl('mb1'))
        .thenAnswer((_) async => 'http://cdn/audio.mp3');

    final url = await repository.getStreamUrl('mb1');
    expect(url, 'http://cdn/audio.mp3');
  });

  test('getTaskStatus delegates to api', () async {
    when(api.getTaskStatus(123)).thenAnswer((_) async => {'status': 'done'});

    final result = await repository.getTaskStatus(123);
    expect(result['status'], 'done');
  });

  test('isTrackDownloaded delegates to storage', () async {
    when(storage.isTrackDownloaded('mb1')).thenAnswer((_) async => true);
    expect(await repository.isTrackDownloaded('mb1'), isTrue);
  });

  test('getDownloadedTracks delegates to storage', () async {
    when(storage.getDownloadedTracks()).thenAnswer((_) async => [track()]);
    final result = await repository.getDownloadedTracks();
    expect(result.first, isA<Track>());
  });

  test('getDownloadedFilePath delegates to storage', () async {
    when(storage.getDownloadedFilePaths())
        .thenAnswer((_) async => {'mb1': '/tmp/mb1.mp3'});
    expect(await repository.getDownloadedFilePath('mb1'), '/tmp/mb1.mp3');
  });

  test('getDownloadedFilePath returns null when not present', () async {
    when(storage.getDownloadedFilePaths()).thenAnswer((_) async => {});
    expect(await repository.getDownloadedFilePath('mb1'), isNull);
  });

  test('removeDownloadedTrack removes from storage when no file', () async {
    when(storage.getDownloadedFilePaths()).thenAnswer((_) async => {});
    when(storage.removeDownloadedTrack('mb1')).thenAnswer((_) async {});

    await repository.removeDownloadedTrack('mb1');

    verify(storage.removeDownloadedTrack('mb1')).called(1);
  });
}