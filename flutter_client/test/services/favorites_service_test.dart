import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/services/favorites_service.dart';
import 'package:spotifree/data/services/api_cache.dart';
import 'package:spotifree/models/track.dart';
import 'package:spotifree/models/album.dart';
import 'package:spotifree/models/artist.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockAuthenticatedHttpClient httpClient;
  late FavoritesService service;

  setUp(() {
    ApiCache().clear();
    httpClient = MockAuthenticatedHttpClient();
    service = FavoritesService(baseUrl: 'http://test/api', http: httpClient);
  });

  http.Response response(int status, [String body = '']) =>
      http.Response(body, status);

  group('getLikedTracks', () {
    test('parses liked tracks', () async {
      when(httpClient.get(Uri.parse('http://test/api/favorites?type=track')))
          .thenAnswer((_) async => response(200, jsonEncode([
                {'id': 'fav1', 'track': trackJson()},
              ])));

      final result = await service.getLikedTracks();

      expect(result, hasLength(1));
      expect(result.first['id'], 'fav1');
      expect(result.first['entity'], isA<Track>());
    });

    test('throws on non-200', () async {
      when(httpClient.get(any)).thenAnswer((_) async => response(500));
      expect(() => service.getLikedTracks(), throwsException);
    });
  });

  group('getLikedAlbums', () {
    test('parses liked albums', () async {
      when(httpClient.get(Uri.parse('http://test/api/favorites?type=album')))
          .thenAnswer((_) async => response(200, jsonEncode([
                {'id': 'fav2', 'album': albumJson()},
              ])));

      final result = await service.getLikedAlbums();

      expect(result.first['id'], 'fav2');
      expect(result.first['entity'], isA<Album>());
    });
  });

  group('getLikedArtists', () {
    test('parses liked artists', () async {
      when(httpClient.get(Uri.parse('http://test/api/favorites?type=artist')))
          .thenAnswer((_) async => response(200, jsonEncode([
                {'id': 'fav3', 'artist': artistJson()},
              ])));

      final result = await service.getLikedArtists();

      expect(result.first['id'], 'fav3');
      expect(result.first['entity'], isA<Artist>());
    });
  });

  group('like/unlike', () {
    test('likeTrack posts and returns id', () async {
      when(httpClient.post(Uri.parse('http://test/api/favorites'),
              body: anyNamed('body')))
          .thenAnswer((_) async => response(201, '{"id":"newfav"}'));

      final result = await service.likeTrack('mb1');

      expect(result['id'], 'newfav');
    });

    test('likeAlbum posts correct payload', () async {
      when(httpClient.post(Uri.parse('http://test/api/favorites'),
              body: anyNamed('body')))
          .thenAnswer((_) async => response(201, '{"id":"newfav"}'));

      await service.likeAlbum('mb1');

      verify(httpClient.post(
        Uri.parse('http://test/api/favorites'),
        body: jsonEncode({'item_type': 'album', 'item_mbid': 'mb1'}),
      )).called(1);
    });

    test('unlikeTrack deletes and succeeds on 204', () async {
      when(httpClient.delete(
              Uri.parse('http://test/api/favorites/fav1?type=track')))
          .thenAnswer((_) async => response(204));

      await service.unlikeTrack('fav1');
    });

    test('unlikeTrack throws on non-204', () async {
      when(httpClient.delete(any)).thenAnswer((_) async => response(404));
      expect(() => service.unlikeTrack('fav1'), throwsException);
    });

    test('likeArtist throws on non-201', () async {
      when(httpClient.post(any, body: anyNamed('body')))
          .thenAnswer((_) async => response(400));
      expect(() => service.likeArtist('mb1'), throwsException);
    });
  });
}