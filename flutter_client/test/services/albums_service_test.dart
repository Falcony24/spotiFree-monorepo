import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/services/albums_service.dart';
import 'package:spotifree/data/services/api_cache.dart';
import 'package:spotifree/models/track.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockAuthenticatedHttpClient httpClient;
  late AlbumsService service;

  setUp(() {
    ApiCache().clear();
    httpClient = MockAuthenticatedHttpClient();
    service = AlbumsService(baseUrl: 'http://test/api', httpClient: httpClient);
  });

  http.Response okResponse(String body) =>
      http.Response(body, 200, headers: {'content-type': 'application/json'});

  group('getAlbums', () {
    test('parses albums from 200 response', () async {
      when(httpClient.get(Uri.parse('http://test/api/albums?limit=20&offset=0')))
          .thenAnswer((_) async => okResponse(
              jsonEncode({'data': [albumJson()], 'total': 1})));

      final result = await service.getAlbums();

      expect(result['total'], 1);
      expect((result['data'] as List).length, 1);
    });

    test('throws on non-200', () async {
      when(httpClient.get(any)).thenAnswer((_) async => http.Response('', 500));

      expect(() => service.getAlbums(), throwsException);
    });
  });

  group('getAlbum', () {
    test('returns album data on 200', () async {
      when(httpClient.get(Uri.parse('http://test/api/albums/mb1')))
          .thenAnswer((_) async => okResponse('{"id":"mb1","title":"T"}'));

      final result = await service.getAlbum('mb1');
      expect(result['id'], 'mb1');
    });

    test('throws on non-200', () async {
      when(httpClient.get(any)).thenAnswer((_) async => http.Response('', 404));
      expect(() => service.getAlbum('mb1'), throwsException);
    });
  });

  group('getAlbumTracks', () {
    test('parses tracks from 200 response', () async {
      when(httpClient.get(Uri.parse('http://test/api/albums/mb1/tracks')))
          .thenAnswer((_) async =>
              okResponse(jsonEncode([trackJson()])));

      final result = await service.getAlbumTracks('mb1');

      expect(result, hasLength(1));
      expect(result.first, isA<Track>());
    });

    test('throws on non-200', () async {
      when(httpClient.get(any)).thenAnswer((_) async => http.Response('', 400));
      expect(() => service.getAlbumTracks('mb1'), throwsException);
    });
  });
}