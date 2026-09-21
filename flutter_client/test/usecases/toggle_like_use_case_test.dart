import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/repositories/toggle_like_strategy.dart';
import 'package:spotifree/domain/usecases/toggle_like_use_case.dart';
import 'package:spotifree/models/track.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockIFavoritesRepository repository;
  late MockModeProvider modeProvider;
  late MockOfflineStorage storage;

  Track item = track(id: 'mb1');

  setUp(() {
    repository = MockIFavoritesRepository();
    modeProvider = MockModeProvider();
    storage = MockOfflineStorage();
  });

  ToggleLikeStrategy<Track> buildStrategy({
    Future<bool> Function(String)? isLiked,
    Future<String?> Function(String)? getFavoriteId,
    Future<void> Function(String)? unlike,
    Future<String> Function(String)? like,
    Future<void> Function(String, Track)? saveToLocal,
    Future<void> Function(String)? removeFromLocal,
  }) {
    return ToggleLikeStrategy<Track>(
      isLiked: isLiked ?? (_) async => false,
      getFavoriteId: getFavoriteId ?? (_) async => 'fav1',
      unlike: unlike ?? (_) async {},
      like: like ?? (_) async => 'fav1',
      saveToLocal: saveToLocal ?? (_, _) async {},
      removeFromLocal: removeFromLocal ?? (_) async {},
      syncQueueType: 'liked_track',
    );
  }

  group('online mode', () {
    test('likes when not currently liked', () async {
      when(modeProvider.isOfflineMode).thenReturn(false);
      var savedFavId = '';
      var savedItem = '';
      final strategy = buildStrategy(
        isLiked: (_) async => false,
        like: (_) async => 'newfav',
        saveToLocal: (favId, t) async {
          savedFavId = favId;
          savedItem = t.id;
        },
      );

      final useCase = ToggleLikeUseCase(
        repository: repository,
        modeProvider: modeProvider,
        strategy: strategy,
        storage: storage,
      );

      await useCase.execute(item);

      expect(savedFavId, 'newfav');
      expect(savedItem, 'mb1');
    });

    test('unlikes when currently liked', () async {
      when(modeProvider.isOfflineMode).thenReturn(false);
      String? unlikedId;
      String? removedId;
      var cleaned = false;
      final strategy = ToggleLikeStrategy<Track>(
        isLiked: (_) async => true,
        getFavoriteId: (_) async => 'fav1',
        unlike: (id) async => unlikedId = id,
        like: (_) async => 'fav1',
        saveToLocal: (_, _) async {},
        removeFromLocal: (id) async => removedId = id,
        syncQueueType: 'liked_track',
        additionalCleanup: (_) async => cleaned = true,
      );

      final useCase = ToggleLikeUseCase(
        repository: repository,
        modeProvider: modeProvider,
        strategy: strategy,
        storage: storage,
      );

      await useCase.execute(item);

      expect(unlikedId, 'fav1');
      expect(removedId, 'mb1');
      expect(cleaned, isTrue);
    });
  });

  group('offline mode', () {
    test('like queues sync add with local id', () async {
      when(modeProvider.isOfflineMode).thenReturn(true);
      final strategy = buildStrategy(isLiked: (_) async => false);

      final useCase = ToggleLikeUseCase(
        repository: repository,
        modeProvider: modeProvider,
        strategy: strategy,
        storage: storage,
      );

      await useCase.execute(item);

      verify(storage.addToSyncQueue('liked_track', 'add', 'mb1',
              payload: null))
          .called(1);
    });

    test('unlike queues sync remove', () async {
      when(modeProvider.isOfflineMode).thenReturn(true);
      final strategy = buildStrategy(isLiked: (_) async => true);

      final useCase = ToggleLikeUseCase(
        repository: repository,
        modeProvider: modeProvider,
        strategy: strategy,
        storage: storage,
      );

      await useCase.execute(item);

      verify(storage.addToSyncQueue('liked_track', 'remove', 'mb1'))
          .called(1);
    });
  });
}