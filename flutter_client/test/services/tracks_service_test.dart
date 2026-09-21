import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/services/tracks_service.dart';

import '../helpers/mocks.mocks.dart';

void main() {
  late MockAuthenticatedHttpClient httpClient;
  late TracksService service;

  setUp(() {
    httpClient = MockAuthenticatedHttpClient();
    service = TracksService(baseUrl: 'http://test/api', http: httpClient);
  });

  http.Response response(int status, [String body = '']) =>
      http.Response(body, status);

  group('getPresignedStreamUrl', () {
    test('returns streamUrl on 200', () async {
      when(httpClient.get(Uri.parse('http://test/api/tracks/mb1/stream')))
          .thenAnswer((_) async => response(
              200, jsonEncode({'streamUrl': 'http://cdn/audio.mp3'})));

      final url = await service.getPresignedStreamUrl('mb1');
      expect(url, 'http://cdn/audio.mp3');
    });

    test('throws PendingException on 202', () async {
      when(httpClient.get(any))
          .thenAnswer((_) async => response(202, '{"taskId":123}'));

      expect(() => service.getPresignedStreamUrl('mb1'),
          throwsA(isA<PendingException>()));
    });

    test('throws when no streamUrl in body', () async {
      when(httpClient.get(any))
          .thenAnswer((_) async => response(200, '{}'));

      expect(() => service.getPresignedStreamUrl('mb1'), throwsException);
    });

    test('throws on other error', () async {
      when(httpClient.get(any)).thenAnswer((_) async => response(404));
      expect(() => service.getPresignedStreamUrl('mb1'), throwsException);
    });
  });

  group('getTaskStatus', () {
    test('returns data on 200', () async {
      when(httpClient.get(Uri.parse('http://test/api/tracks/tasks/123')))
          .thenAnswer((_) async => response(200, '{"status":"done"}'));

      final result = await service.getTaskStatus(123);
      expect(result['status'], 'done');
    });

    test('throws on non-200', () async {
      when(httpClient.get(any)).thenAnswer((_) async => response(500));
      expect(() => service.getTaskStatus(123), throwsException);
    });
  });
}