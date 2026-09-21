import 'package:flutter_test/flutter_test.dart';
import 'package:spotifree/data/services/api_cache.dart';

void main() {
  group('ApiCache', () {
    final cache = ApiCache();

    setUp(() {
      cache.clear();
    });

    test('get returns null for missing key', () {
      expect(cache.get<String>('missing'), isNull);
    });

    test('set then get returns stored value', () {
      cache.set('key', {'a': 1});
      expect(cache.get<Map<String, dynamic>>('key'), {'a': 1});
    });

    test('entry expires after TTL', () async {
      cache.set('key', 'value', ttl: const Duration(milliseconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(cache.get<String>('key'), isNull);
    });

    test('invalidate removes key', () {
      cache.set('key', 'value');
      cache.invalidate(key: 'key');
      expect(cache.get<String>('key'), isNull);
    });

    test('invalidate removes by prefix', () {
      cache.set('albums_1', 'a');
      cache.set('albums_2', 'b');
      cache.set('other', 'c');
      cache.invalidate(prefix: 'albums_');
      expect(cache.get<String>('albums_1'), isNull);
      expect(cache.get<String>('albums_2'), isNull);
      expect(cache.get<String>('other'), 'c');
    });

    test('clear removes everything', () {
      cache.set('a', 1);
      cache.set('b', 2);
      cache.clear();
      expect(cache.get<int>('a'), isNull);
      expect(cache.get<int>('b'), isNull);
    });
  });
}