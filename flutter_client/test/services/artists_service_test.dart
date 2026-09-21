import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/services/artists_service.dart';
import 'package:spotifree/models/album.dart';
import 'package:spotifree/models/track.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockAuthenticatedHttpClient httpClient;
  late ArtistsService service;

  setUp(() {
    httpClient = MockAuthenticatedHttpClient();
    service =
        ArtistsService(baseUrl: 'http://test/api', httpClient: httpClient);
  });

  http.Response okResponse(String body) =>
      http.Response(body, 200, headers: {'content-type': 'application/json'});

  group('getArtist', () {
    test('returns artist data on 200', () async {
      when(httpClient.get(Uri.parse('http://test/api/artists/mb1')))
          .thenAnswer((_) async => okResponse(jsonEncode(artistJson())));

      final result = await service.getArtist('mb1');
      expect(result['id'], 'mbid-artist-1');
    });

    test('throws on non-200', () async {
      when(httpClient.get(any)).thenAnswer((_) async => http.Response('', 404));
      expect(() => service.getArtist('mb1'), throwsException);
    });
  });

  group('getArtistAlbums', () {
    test('maps albums from data list', () async {
      final payload = {
        'data': [albumJson()],
        'total': 1,
        'limit': 20,
        'offset': 0,
      };
      when(httpClient.get(
              Uri.parse('http://test/api/artists/mb1/albums?limit=20&offset=0')))
          .thenAnswer((_) async => okResponse(jsonEncode(payload)));

      final result = await service.getArtistAlbums('mb1');

      expect(result['total'], 1);
      expect((result['data'] as List).first, isA<Album>());
    });

    test('throws on non-200', () async {
      when(httpClient.get(any)).thenAnswer((_) async => http.Response('', 500));
      expect(() => service.getArtistAlbums('mb1'), throwsException);
    });
  });

  group('getArtistTracks', () {
    test('maps tracks from data list', () async {
      final payload = {
        'data': [trackJson()],
        'total': 1,
        'limit': 20,
        'offset': 0,
      };
      when(httpClient.get(
              Uri.parse('http://test/api/artists/mb1/tracks?limit=20&offset=0')))
          .thenAnswer((_) async => okResponse(jsonEncode(payload)));

      final result = await service.getArtistTracks('mb1');

      expect((result['data'] as List).first, isA<Track>());
    });

    test('throws on non-200', () async {
      when(httpClient.get(any)).thenAnswer((_) async => http.Response('', 500));
      expect(() => service.getArtistTracks('mb1'), throwsException);
    });
  });
}