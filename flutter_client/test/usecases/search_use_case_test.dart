import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:spotifree/domain/usecases/search_use_case.dart';

import '../helpers/mocks.mocks.dart';

void main() {
  late MockSearchService searchService;
  late SearchUseCase useCase;

  setUp(() {
    searchService = MockSearchService();
    useCase = SearchUseCase(searchService: searchService);
  });

  test('delegates query and options to service', () async {
    when(searchService.search('abc', type: 'track', limit: 10, offset: 5))
        .thenAnswer((_) async => {'result': 'ok'});

    final result =
        await useCase.execute('abc', type: 'track', limit: 10, offset: 5);

    expect(result['result'], 'ok');
    verify(searchService.search('abc', type: 'track', limit: 10, offset: 5))
        .called(1);
  });

  test('uses defaults when options omitted', () async {
    when(searchService.search('abc', type: null, limit: 20, offset: 0))
        .thenAnswer((_) async => {'result': 'ok'});

    await useCase.execute('abc');

    verify(searchService.search('abc', type: null, limit: 20, offset: 0))
        .called(1);
  });
}