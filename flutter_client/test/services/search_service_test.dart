import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/services/search_service.dart';
import 'package:spotifree/models/album.dart';
import 'package:spotifree/models/artist.dart';
import 'package:spotifree/models/track.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockAuthenticatedHttpClient httpClient;
  late SearchService service;

  setUp(() {
    httpClient = MockAuthenticatedHttpClient();
    service = SearchService(baseUrl: 'http://test/api', http: httpClient);
  });

  http.Response okResponse(String body) =>
      http.Response(body, 200, headers: {'content-type': 'application/json'});

  test('search parses artists, albums and tracks on 200', () async {
    final payload = {
      'artists': {
        'data': [artistJson()],
        'total': 1,
      },
      'albums': {
        'data': [albumJson()],
        'total': 1,
      },
      'tracks': {
        'data': [trackJson()],
        'total': 1,
      },
    };
    when(httpClient.get(any))
        .thenAnswer((_) async => okResponse(jsonEncode(payload)));

    final result = await service.search('query');

    expect((result['artists']['data'] as List).first, isA<Artist>());
    expect((result['albums']['data'] as List).first, isA<Album>());
    expect((result['tracks']['data'] as List).first, isA<Track>());
  });

  test('search with type includes type param in URL', () async {
    when(httpClient.get(any))
        .thenAnswer((_) async => okResponse(jsonEncode({
              'artists': {'data': [], 'total': 0},
              'albums': {'data': [], 'total': 0},
              'tracks': {'data': [], 'total': 0},
            })));

    await service.search('x', type: 'track');

    final uri = verify(httpClient.get(captureAny)).captured.single as Uri;
    expect(uri.queryParameters['q'], 'x');
    expect(uri.queryParameters['type'], 'track');
  });

  test('throws on non-200', () async {
    when(httpClient.get(any)).thenAnswer((_) async => http.Response('', 500));
    expect(() => service.search('x'), throwsException);
  });
}