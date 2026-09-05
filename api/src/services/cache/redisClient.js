import Redis from 'ioredis';
import '../../loadEnv.js';

const defaultTtl = parseInt(process.env.CACHE_TTL_DEFAULT || '900', 10); // 15min

export const TTLS = {
  mbEntity: parseInt(process.env.CACHE_TTL_MB || '86400', 10), // 24h
  search: parseInt(process.env.CACHE_TTL_SEARCH || '600', 10), // 10min
};

const isTest = process.env.NODE_ENV === 'test';

const redis = new Redis({
  host: process.env.REDIS_HOST || 'localhost',
  port: parseInt(process.env.REDIS_PORT || '6379', 10),
  maxRetriesPerRequest: 1,
  lazyConnect: false,
  retryStrategy: isTest ? (times) => (times > 3 ? null : 100) : undefined,
});

redis.on('error', (err) => {
  console.warn(`Redis cache error: ${err.message}`);
});

export async function cacheGet(key) {
  try {
    const raw = await redis.get(key);
    return raw ? JSON.parse(raw) : null;
  } catch (err) {
    console.warn(`Cache get failed for ${key}: ${err.message}`);
    return null;
  }
}

export async function cacheSet(key, value, ttl = defaultTtl) {
  try {
    await redis.set(key, JSON.stringify(value), 'EX', ttl);
  } catch (err) {
    console.warn(`Cache set failed for ${key}: ${err.message}`);
  }
}

// Returns cached value or fetches, caches and returns it.
export async function withCache(key, ttl, fetchFn) {
  const cached = await cacheGet(key);
  if (cached !== null) return cached;
  const value = await fetchFn();
  if (value !== null && value !== undefined) {
    await cacheSet(key, value, ttl);
  }
  return value;
}

export async function invalidatePattern(pattern) {
  try {
    const keys = await redis.keys(pattern);
    if (keys.length) await redis.del(keys);
    return keys.length;
  } catch (err) {
    console.warn(`Cache invalidation failed for ${pattern}: ${err.message}`);
    return 0;
  }
}

// Drop all cached MusicBrainz entities and search results
export async function invalidateMbCache() {
  const removed = await invalidatePattern('mb:*') + await invalidatePattern('search:*');
  console.log(`Invalidated ${removed} cache keys`);
  return removed;
}

export default redis;
