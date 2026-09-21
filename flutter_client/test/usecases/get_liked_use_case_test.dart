import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/repositories/get_liked_strategy.dart';
import 'package:spotifree/domain/usecases/get_liked_use_case.dart';
import 'package:spotifree/models/track.dart';
import 'package:spotifree/utils/constants.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockModeProvider modeProvider;

  Map<String, dynamic> item(String id) => {'id': id, 'entity': track()};

  GetLikedStrategy<Track> buildStrategy(
      Future<List<Map<String, dynamic>>> Function(
              {required DataSource source, bool forceRefresh})
          fetch) {
    return GetLikedStrategy<Track>(fetch: fetch);
  }

  setUp(() {
    modeProvider = MockModeProvider();
  });

  test('online uses remote source and maps items', () async {
    when(modeProvider.isOfflineMode).thenReturn(false);
    final strategy = buildStrategy(
        ({required DataSource source, bool forceRefresh = false}) async {
      return [item('fav1')];
    });

    final useCase =
        GetLikedUseCase(modeProvider: modeProvider, strategy: strategy);
    final result = await useCase.execute();

    expect(result, hasLength(1));
    expect(result.first['favoriteId'], 'fav1');
  });

  test('offline uses local source', () async {
    when(modeProvider.isOfflineMode).thenReturn(true);
    DataSource? capturedSource;
    final strategy = buildStrategy(
        ({required DataSource source, bool forceRefresh = false}) async {
      capturedSource = source;
      return [item('fav1')];
    });

    final useCase =
        GetLikedUseCase(modeProvider: modeProvider, strategy: strategy);
    await useCase.execute();

    expect(capturedSource, DataSource.local);
  });

  test('falls back to local on remote failure', () async {
    when(modeProvider.isOfflineMode).thenReturn(false);
    var calls = 0;
    final strategy = buildStrategy(
        ({required DataSource source, bool forceRefresh = false}) async {
      calls++;
      if (calls == 1) throw Exception();
      return [item('fav1')];
    });

    final useCase =
        GetLikedUseCase(modeProvider: modeProvider, strategy: strategy);
    final result = await useCase.execute();

    expect(result, hasLength(1));
    expect(calls, 2);
  });
}