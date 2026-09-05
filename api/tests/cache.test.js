import redis, { cacheGet, cacheSet, withCache, invalidatePattern, invalidateMbCache }
  from '../src/services/cache/redisClient.js';

afterAll(() => {
  redis.disconnect();
});

describe('Cache service', () => {
  it('should round-trip a value through cacheSet/cacheGet', async () => {
    await cacheSet('test:roundtrip', { hello: 'world' }, 60);
    const value = await cacheGet('test:roundtrip');
    expect(value).toEqual({ hello: 'world' });
    await redis.del('test:roundtrip');
  });

  it('should return null for missing keys', async () => {
    expect(await cacheGet('test:definitely-missing')).toBeNull();
  });

  it('withCache should fetch once and serve subsequent calls from cache', async () => {
    let calls = 0;
    const fetcher = async () => {
      calls += 1;
      return { n: calls };
    };

    const first = await withCache('test:withcache', 60, fetcher);
    const second = await withCache('test:withcache', 60, fetcher);

    expect(first).toEqual({ n: 1 });
    expect(second).toEqual({ n: 1 });
    expect(calls).toBe(1);
    await redis.del('test:withcache');
  });

  it('should set keys with a TTL', async () => {
    await cacheSet('test:ttl', 'v', 60);
    const ttl = await redis.ttl('test:ttl');
    expect(ttl).toBeGreaterThan(0);
    expect(ttl).toBeLessThanOrEqual(60);
    await redis.del('test:ttl');
  });

  it('invalidatePattern should delete matching keys only', async () => {
    await cacheSet('test:inv:a', 1, 60);
    await cacheSet('test:inv:b', 2, 60);
    await cacheSet('test:other', 3, 60);

    const removed = await invalidatePattern('test:inv:*');
    expect(removed).toBe(2);
    expect(await cacheGet('test:inv:a')).toBeNull();
    expect(await cacheGet('test:other')).toBe(3);
    await redis.del('test:other');
  });

  it('invalidateMbCache should clear mb:* and search:* keys', async () => {
    await cacheSet('mb:artist:xyz', { name: 'x' }, 60);
    await cacheSet('search:all:20:0:test', { artists: [] }, 60);
    await cacheSet('test:keep', 1, 60);

    await invalidateMbCache();
    expect(await cacheGet('mb:artist:xyz')).toBeNull();
    expect(await cacheGet('search:all:20:0:test')).toBeNull();
    expect(await cacheGet('test:keep')).toBe(1);
    await redis.del('test:keep');
  });
});
