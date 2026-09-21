import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/services/playlists_service.dart';
import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/models/track.dart';

import '../helpers/mocks.mocks.dart';
import '../helpers/test_fixtures.dart';

void main() {
  late MockAuthenticatedHttpClient httpClient;
  late PlaylistsService service;

  setUp(() {
    httpClient = MockAuthenticatedHttpClient();
    service =
        PlaylistsService(baseUrl: 'http://test/api', http: httpClient);
  });

  http.Response response(int status, [String body = '']) =>
      http.Response(body, status);

  group('getPlaylists', () {
    test('returns raw data on 200', () async {
      when(httpClient.get(
              Uri.parse('http://test/api/playlists?limit=20&offset=0')))
          .thenAnswer((_) async => response(
              200, jsonEncode({'data': [playlistJson()], 'total': 1})));

      final result = await service.getPlaylists();
      expect(result['total'], 1);
    });

    test('throws on non-200', () async {
      when(httpClient.get(any)).thenAnswer((_) async => response(500));
      expect(() => service.getPlaylists(), throwsException);
    });
  });

  group('createPlaylist', () {
    test('returns playlist on 201', () async {
      when(httpClient.post(Uri.parse('http://test/api/playlists'), body: anyNamed('body')))
          .thenAnswer((_) async => response(
              201, jsonEncode({'id': 'p1', 'name': 'My List', 'is_public': false})));

      final result = await service.createPlaylist('My List');

      expect(result, isA<Playlist>());
      expect(result.id, 'p1');
      expect(result.name, 'My List');
    });

    test('throws on non-201', () async {
      when(httpClient.post(any, body: anyNamed('body')))
          .thenAnswer((_) async => response(400));
      expect(() => service.createPlaylist('x'), throwsException);
    });
  });

  group('deletePlaylist', () {
    test('succeeds on 204', () async {
      when(httpClient.delete(Uri.parse('http://test/api/playlists/p1')))
          .thenAnswer((_) async => response(204));
      await service.deletePlaylist('p1');
    });

    test('throws on non-204', () async {
      when(httpClient.delete(any)).thenAnswer((_) async => response(500));
      expect(() => service.deletePlaylist('p1'), throwsException);
    });
  });

  group('getPlaylistDetail', () {
    test('parses playlist and tracks on 200', () async {
      when(httpClient.get(Uri.parse('http://test/api/playlists/p1')))
          .thenAnswer((_) async => response(200, jsonEncode({
                'playlist': playlistJson(),
                'tracks': [{'track': trackJson()}],
              })));

      final result = await service.getPlaylistDetail('p1');
      expect(result['playlist'], isA<Playlist>());
      expect(result['tracks'], hasLength(1));
      expect((result['tracks'] as List).first, isA<Track>());
    });

    test('throws on non-200', () async {
      when(httpClient.get(any)).thenAnswer((_) async => response(404));
      expect(() => service.getPlaylistDetail('p1'), throwsException);
    });
  });

  group('addTrackToPlaylist', () {
    test('succeeds on 201', () async {
      when(httpClient.post(Uri.parse('http://test/api/playlists/p1/tracks'),
              body: anyNamed('body')))
          .thenAnswer((_) async => response(201));
      await service.addTrackToPlaylist('p1', 'mb1');
    });

    test('throws on non-201', () async {
      when(httpClient.post(any, body: anyNamed('body')))
          .thenAnswer((_) async => response(400));
      expect(() => service.addTrackToPlaylist('p1', 'mb1'), throwsException);
    });
  });

  group('removeTrackFromPlaylist', () {
    test('succeeds on 204', () async {
      when(httpClient.delete(Uri.parse('http://test/api/playlists/p1/tracks/mb1')))
          .thenAnswer((_) async => response(204));
      await service.removeTrackFromPlaylist('p1', 'mb1');
    });

    test('throws on non-204', () async {
      when(httpClient.delete(any)).thenAnswer((_) async => response(500));
      expect(() => service.removeTrackFromPlaylist('p1', 'mb1'), throwsException);
    });
  });
}