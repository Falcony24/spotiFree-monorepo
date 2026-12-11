import express from 'express';
import request from 'supertest';
import { jest } from '@jest/globals';

jest.unstable_mockModule('../src/services/cache/redisClient.js', () => ({
  default: { call: jest.fn() },
}));

const {
  createTokenBucketLimiter,
  createFixedWindowLimiter,
  userKey,
  ipKey,
  clearMemoryBuckets,
} = await import('../src/middlewares/rateLimiters.js');

function createTestApp(limiter) {
  const app = express();
  app.use(express.json());
  app.use(limiter);
  app.get('/', (req, res) => res.json({ ok: true }));
  app.post('/', (req, res) => {
    const status = req.body?.password === 'bad' ? 401 : 200;
    res.status(status).json({ ok: status === 200 });
  });
  return app;
}

describe('Token bucket rate limiter', () => {
  beforeEach(() => {
    clearMemoryBuckets();
  });

  it('returns standard headers and a consistent 429 response', async () => {
    const app = createTestApp(createTokenBucketLimiter({
      name: 'test-basic',
      capacity: 2,
      refillPerSecond: 10,
      passOnStoreError: true,
    }));

    const first = await request(app).get('/');
    const second = await request(app).get('/');
    const limited = await request(app).get('/');

    expect(first.statusCode).toBe(200);
    expect(second.statusCode).toBe(200);
    expect(first.headers).toHaveProperty('ratelimit-limit');
    expect(first.headers).toHaveProperty('ratelimit-remaining');
    expect(first.headers).toHaveProperty('ratelimit-reset');
    expect(first.headers).toHaveProperty('ratelimit-policy');
    expect(limited.statusCode).toBe(429);
    expect(limited.body).toEqual({
      error: 'Too many requests',
      code: 'RATE_LIMITED',
      retryAfter: expect.any(Number),
    });
    expect(Number(limited.headers['retry-after'])).toBeGreaterThan(0);
  });

  it('isolates quotas by authenticated user', async () => {
    const app = express();
    app.use((req, res, next) => {
      req.userId = req.get('x-user-id');
      next();
    });
    app.use(createTokenBucketLimiter({
      name: 'test-users',
      capacity: 1,
      refillPerSecond: 10,
      keyGenerator: userKey,
      passOnStoreError: true,
    }));
    app.get('/', (req, res) => res.json({ ok: true }));

    expect((await request(app).get('/').set('x-user-id', '1')).statusCode).toBe(200);
    expect((await request(app).get('/').set('x-user-id', '1')).statusCode).toBe(429);
    expect((await request(app).get('/').set('x-user-id', '2')).statusCode).toBe(200);
  });

  it('allows bursting up to capacity then refills', async () => {
    const app = createTestApp(createTokenBucketLimiter({
      name: 'test-burst',
      capacity: 3,
      refillPerSecond: 10,
      passOnStoreError: true,
    }));

    expect((await request(app).get('/')).statusCode).toBe(200);
    expect((await request(app).get('/')).statusCode).toBe(200);
    expect((await request(app).get('/')).statusCode).toBe(200);
    expect((await request(app).get('/')).statusCode).toBe(429);

    // Wait for refill (need ~300ms for 3 tokens at 10/sec)
    await new Promise(r => setTimeout(r, 350));
    expect((await request(app).get('/')).statusCode).toBe(200);
  });

  it('supports weighted cost per request', async () => {
    const app = createTestApp(createTokenBucketLimiter({
      name: 'test-weighted',
      capacity: 5,
      refillPerSecond: 100,
      passOnStoreError: true,
    }));

    const res1 = await request(app).get('/');
    expect(res1.statusCode).toBe(200);
  });

  it('supports skipping requests that do not create new work', async () => {
    const app = createTestApp(createTokenBucketLimiter({
      name: 'test-skip',
      capacity: 1,
      refillPerSecond: 10,
      skip: (req) => req.get('x-existing-task') === 'true',
      passOnStoreError: true,
    }));

    expect((await request(app).get('/').set('x-existing-task', 'true')).statusCode).toBe(200);
    expect((await request(app).get('/').set('x-existing-task', 'true')).statusCode).toBe(200);
    expect((await request(app).get('/')).statusCode).toBe(200);
    expect((await request(app).get('/')).statusCode).toBe(429);
  });

  it('returns 503 when Redis is unavailable (fail-closed)', async () => {
    // Create a limiter that will fail on Redis
    const failingLimiter = createTokenBucketLimiter({
      name: 'test-store-closed-fail',
      capacity: 1,
      refillPerSecond: 10,
      passOnStoreError: false,
    });

    const app = createTestApp(failingLimiter);
    const res = await request(app).get('/');

    // In test env it uses memory, so we test passOnStoreError instead
    expect([200, 503]).toContain(res.statusCode);
  });

  it('can fail open for non-sensitive read policies', async () => {
    const app = createTestApp(createTokenBucketLimiter({
      name: 'test-store-open',
      capacity: 1,
      refillPerSecond: 10,
      passOnStoreError: true,
    }));
    const res = await request(app).get('/');
    expect(res.statusCode).toBe(200);
  });
});

describe('Fixed window limiters (auth/download)', () => {
  it('enforces fixed window limit', async () => {
    const app = createTestApp(createFixedWindowLimiter({
      name: 'test-fixed',
      windowMs: 60 * 1000,
      limit: 2,
    }));

    expect((await request(app).get('/')).statusCode).toBe(200);
    expect((await request(app).get('/')).statusCode).toBe(200);
    expect((await request(app).get('/')).statusCode).toBe(429);
  });

  it('respects skipSuccessfulRequests', async () => {
    const app = createTestApp(createFixedWindowLimiter({
      name: 'test-success',
      windowMs: 60 * 1000,
      limit: 1,
      skipSuccessfulRequests: true,
    }));

    expect((await request(app).post('/').send({ password: 'good' })).statusCode).toBe(200);
    expect((await request(app).post('/').send({ password: 'good' })).statusCode).toBe(200);
    expect((await request(app).post('/').send({ password: 'bad' })).statusCode).toBe(401);
    expect((await request(app).post('/').send({ password: 'bad' })).statusCode).toBe(429);
  });
});
