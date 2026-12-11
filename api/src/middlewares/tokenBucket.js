import '../loadEnv.js';
import crypto from 'crypto';
import redis from '../services/cache/redisClient.js';

const TEST_LIMIT = 100000;

export function positiveInteger(value, fallback) {
  if (value === undefined || value === '') return fallback;
  const parsed = Number(value);
  return Number.isInteger(parsed) && parsed > 0 ? parsed : fallback;
}

export function configuredLimit(name, productionDefault) {
  const fallback = process.env.NODE_ENV === 'test' ? TEST_LIMIT : productionDefault;
  return positiveInteger(process.env[name], fallback);
}

export const ipKey = (req) => {
  const ip = req.ip;
  if (!ip) return 'unknown';
  if (ip.includes(':')) {
    return ip.split(':').slice(0, 4).join(':') + '::/64';
  }
  return ip;
};

export const userKey = (req) => `user:${req.userId ?? ipKey(req)}`;

function loginFailureKey(req) {
  const username = typeof req.body?.username === 'string'
    ? req.body.username.trim().toLowerCase()
    : '';
  const usernameHash = crypto.createHash('sha256').update(username).digest('hex');
  return `${ipKey(req)}:username:${usernameHash}`;
}

const skipReadOnly = (req) => ['GET', 'HEAD', 'OPTIONS'].includes(req.method);

// In-memory token bucket for test environment
const memoryBuckets = new Map();

function memoryAtomicDecrement(key, cost, capacity, refillPerSecond) {
  const now = Date.now();
  let bucket = memoryBuckets.get(key);

  if (!bucket) {
    bucket = { tokens: capacity, lastRefill: now };
    memoryBuckets.set(key, bucket);
  }

  const elapsed = (now - bucket.lastRefill) / 1000;
  const refill = elapsed * refillPerSecond;
  bucket.tokens = Math.min(capacity, bucket.tokens + refill);
  bucket.lastRefill = now;

  const allowed = bucket.tokens >= cost;
  if (allowed) {
    bucket.tokens -= cost;
  }

  const remaining = Math.max(0, bucket.tokens);
  const resetAfter = allowed ? 0 : Math.ceil((cost - bucket.tokens) / refillPerSecond);

  return {
    allowed,
    remaining,
    resetAfter,
    capacity,
  };
}

async function atomicDecrement(key, cost, capacity, refillPerSecond, passOnStoreError) {
  // Always try memory first in test mode
  if (process.env.NODE_ENV === 'test') {
    return memoryAtomicDecrement(key, cost, capacity, refillPerSecond);
  }

  const lua = `
    local key = KEYS[1]
    local cost = tonumber(ARGV[1])
    local capacity = tonumber(ARGV[2])
    local refillPerSecond = tonumber(ARGV[3])
    local now = tonumber(ARGV[4])
    local ttl = math.ceil(capacity / refillPerSecond) + 1

    local bucket = redis.call('HMGET', key, 'tokens', 'lastRefill')
    local tokens = tonumber(bucket[1])
    local lastRefill = tonumber(bucket[2])

    if tokens == nil then
      tokens = capacity
      lastRefill = now
    else
      local elapsed = (now - lastRefill) / 1000
      local refill = elapsed * refillPerSecond
      tokens = math.min(capacity, tokens + refill)
      lastRefill = now
    end

    local allowed = tokens >= cost
    if allowed then
      tokens = tokens - cost
    end

    redis.call('HMSET', key, 'tokens', tokens, 'lastRefill', lastRefill)
    redis.call('EXPIRE', key, ttl)

    local remaining = math.max(0, tokens)
    local resetAfter = 0
    if not allowed then
      resetAfter = math.ceil((cost - tokens) / refillPerSecond)
    end

    return {allowed and 1 or 0, remaining, resetAfter, capacity}
  `;

  try {
    const now = Date.now();
    const result = await redis.eval(lua, 1, key, cost, capacity, refillPerSecond, now);
    return {
      allowed: result[0] === 1,
      remaining: result[1],
      resetAfter: result[2],
      capacity: result[3],
    };
  } catch (err) {
    // Fallback to memory if Redis fails and passOnStoreError
    if (passOnStoreError) {
      return memoryAtomicDecrement(key, cost, capacity, refillPerSecond);
    }
    throw err;
  }
}

export function createTokenBucketLimiter({
  name,
  capacity,
  refillPerSecond,
  keyGenerator = ipKey,
  skip,
  cost = 1,
  passOnStoreError = false,
  code = 'RATE_LIMITED',
}) {
  const keyPrefix = `tb:${name}:`;

  return async (req, res, next) => {
    if (skip && skip(req)) return next();

    try {
      const key = keyPrefix + keyGenerator(req);
      const result = await atomicDecrement(key, cost, capacity, refillPerSecond, passOnStoreError);

      const resetSeconds = result.resetAfter > 0 ? result.resetAfter : Math.ceil((capacity - result.remaining) / refillPerSecond) || 1;

      res.set('RateLimit-Limit', String(capacity));
      res.set('RateLimit-Remaining', String(result.remaining));
      res.set('RateLimit-Reset', String(resetSeconds));
      res.set('RateLimit-Policy', `${capacity};w=${Math.ceil(capacity / refillPerSecond)}`);
      res.set('Retry-After', String(resetSeconds));

      if (!result.allowed) {
        return res.status(429).json({
          error: 'Too many requests',
          code,
          retryAfter: resetSeconds,
        });
      }

      next();
    } catch (err) {
      console.error('Token bucket error:', err);
      if (passOnStoreError) {
        return next();
      }
      return res.status(503).json({
        error: 'Rate limiter unavailable',
        code: 'RATE_LIMITER_UNAVAILABLE',
        retryAfter: 5,
      });
    }
  };
}

export const tokenBucketPolicies = {
  global: {
    name: 'global',
    capacity: configuredLimit('TB_GLOBAL_CAPACITY', 200),
    refillPerSecond: configuredLimit('TB_GLOBAL_REFILL', 1000) / (15 * 60),
    passOnStoreError: true,
  },
  catalog: {
    name: 'catalog',
    capacity: configuredLimit('TB_CATALOG_CAPACITY', 100),
    refillPerSecond: configuredLimit('TB_CATALOG_REFILL', 600) / (5 * 60),
    passOnStoreError: true,
  },
  searchBurst: {
    name: 'search-burst',
    capacity: configuredLimit('TB_SEARCH_BURST_CAPACITY', 20),
    refillPerSecond: configuredLimit('TB_SEARCH_BURST_REFILL', 20) / 10,
    passOnStoreError: true,
  },
  search: {
    name: 'search',
    capacity: configuredLimit('TB_SEARCH_CAPACITY', 60),
    refillPerSecond: configuredLimit('TB_SEARCH_REFILL', 60) / 60,
    passOnStoreError: true,
  },
  writes: {
    name: 'writes',
    capacity: configuredLimit('TB_WRITES_CAPACITY', 150),
    refillPerSecond: configuredLimit('TB_WRITES_REFILL', 600) / (60 * 60),
    keyGenerator: userKey,
    skip: skipReadOnly,
    passOnStoreError: true,
  },
  stream: {
    name: 'stream',
    capacity: configuredLimit('TB_STREAM_CAPACITY', 30),
    refillPerSecond: configuredLimit('TB_STREAM_REFILL', 180) / (15 * 60),
    keyGenerator: userKey,
    passOnStoreError: true,
  },
  taskStatus: {
    name: 'task-status',
    capacity: configuredLimit('TB_TASK_STATUS_CAPACITY', 120),
    refillPerSecond: configuredLimit('TB_TASK_STATUS_REFILL', 120) / 60,
    keyGenerator: userKey,
    passOnStoreError: true,
  },
  taskPoll: {
    name: 'task-poll',
    capacity: configuredLimit('TB_TASK_POLL_CAPACITY', 2),
    refillPerSecond: configuredLimit('TB_TASK_POLL_REFILL', 30) / 60,
    keyGenerator: (req) => `${userKey(req)}:task:${req.params.taskId}`,
    passOnStoreError: true,
  },
  audio: {
    name: 'audio',
    capacity: configuredLimit('TB_AUDIO_CAPACITY', 50),
    refillPerSecond: configuredLimit('TB_AUDIO_REFILL', 300) / (15 * 60),
    keyGenerator: userKey,
    passOnStoreError: true,
  },
};

export function createRateLimiterFromPolicy(policy, overrides = {}) {
  return createTokenBucketLimiter({ ...policy, ...overrides });
}

export { loginFailureKey, skipReadOnly };
export function clearMemoryBuckets() {
  memoryBuckets.clear();
}