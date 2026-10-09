import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mockito/mockito.dart';

import 'package:spotifree/data/services/authenticated_http_client.dart';

import '../helpers/mocks.mocks.dart';

void main() {
  late MockClient client;
  late MockAuthService authService;
  late AuthenticatedHttpClient httpClient;

  setUp(() {
    client = MockClient();
    authService = MockAuthService();
    httpClient = AuthenticatedHttpClient(authService: authService, client: client);
  });

  http.Response response(int status, [String body = '']) =>
      http.Response(body, status);

  test('get adds Authorization header when token available', () async {
    when(authService.getAccessToken()).thenAnswer((_) async => 'token123');
    when(client.get(any, headers: anyNamed('headers')))
        .thenAnswer((_) async => response(200, 'ok'));

    final result = await httpClient.get(Uri.parse('http://test/api/x'));

    expect(result.statusCode, 200);
    final headers = verify(client.get(any, headers: captureAnyNamed('headers')))
        .captured
        .single as Map<String, String>;
    expect(headers['Authorization'], 'Bearer token123');
  });

  test('get omits Authorization header when no token', () async {
    when(authService.getAccessToken()).thenAnswer((_) async => null);
    when(client.get(any, headers: anyNamed('headers')))
        .thenAnswer((_) async => response(200, 'ok'));

    await httpClient.get(Uri.parse('http://test/api/x'));

    final headers = verify(client.get(any, headers: captureAnyNamed('headers')))
        .captured
        .single as Map<String, String>;
    expect(headers.containsKey('Authorization'), isFalse);
  });

  test('retries once after 401 when refresh succeeds', () async {
    when(authService.getAccessToken()).thenAnswer((_) async => 'token');
    when(authService.refreshToken()).thenAnswer((_) async => true);
    var calls = 0;
    when(client.get(any, headers: anyNamed('headers')))
        .thenAnswer((_) async {
      calls++;
      return calls == 1 ? response(401) : response(200, 'ok');
    });

    final result = await httpClient.get(Uri.parse('http://test/api/x'));

    expect(result.statusCode, 200);
    expect(calls, 2);
  });

  test('throws UnauthorizedException when session is invalidated', () async {
    // Refresh failed and tokens were cleared by the server rejection.
    var tokenCalls = 0;
    when(authService.getAccessToken()).thenAnswer((_) async {
      tokenCalls++;
      return tokenCalls == 1 ? 'token' : null;
    });
    when(authService.refreshToken()).thenAnswer((_) async => false);
    when(authService.logout()).thenAnswer((_) async {});
    when(client.get(any, headers: anyNamed('headers')))
        .thenAnswer((_) async => response(401));

    await expectLater(
        httpClient.get(Uri.parse('http://test/api/x')),
        throwsA(isA<UnauthorizedException>()));
    verify(authService.logout()).called(1);
  });

  test('throws transient error (no logout) when refresh fails but tokens kept',
      () async {
    when(authService.getAccessToken()).thenAnswer((_) async => 'token');
    when(authService.refreshToken()).thenAnswer((_) async => false);
    when(client.get(any, headers: anyNamed('headers')))
        .thenAnswer((_) async => response(401));

    await expectLater(
        httpClient.get(Uri.parse('http://test/api/x')),
        throwsA(isA<Exception>()));
    verifyNever(authService.logout());
  });

  test('does not retry on non-401 error', () async {
    when(authService.getAccessToken()).thenAnswer((_) async => 'token');
    when(client.get(any, headers: anyNamed('headers')))
        .thenAnswer((_) async => response(500));

    final result = await httpClient.get(Uri.parse('http://test/api/x'));

    expect(result.statusCode, 500);
    verify(client.get(any, headers: anyNamed('headers'))).called(1);
  });
}