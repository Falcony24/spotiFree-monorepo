import '../loadEnv.js';
import rateLimit from 'express-rate-limit';
import { RedisStore } from 'rate-limit-redis';
import redis from '../services/cache/redisClient.js';
import {
  createTokenBucketLimiter,
  tokenBucketPolicies,
  createRateLimiterFromPolicy,
  ipKey,
  userKey,
  loginFailureKey,
  configuredLimit,
  skipReadOnly,
  clearMemoryBuckets,
} from './tokenBucket.js';

const MINUTE = 60 * 1000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

function retryAfterSeconds(req, windowMs) {
  const resetTime = req.rateLimit?.resetTime;
  if (!resetTime) return Math.ceil(windowMs / 1000);
  return Math.max(1, Math.ceil((resetTime.getTime() - Date.now()) / 1000));
}

function createRedisStore(name) {
  return new RedisStore({
    prefix: `rl:${name}:`,
    sendCommand: (command, ...args) => redis.call(command, ...args),
  });
}

function createFixedWindowLimiter({
  name,
  windowMs,
  limit,
  keyGenerator = ipKey,
  skip,
  skipSuccessfulRequests = false,
  passOnStoreError = false,
  code = 'RATE_LIMITED',
  store,
}) {
  const isTest = process.env.NODE_ENV === 'test';
  const limiter = rateLimit({
    windowMs,
    limit,
    keyGenerator,
    skip,
    skipSuccessfulRequests,
    passOnStoreError,
    store: store || (isTest ? undefined : createRedisStore(name)),
    standardHeaders: 'draft-8',
    legacyHeaders: false,
    identifier: name,
    validate: isTest ? false : true,
    handler: (req, res, _next, options) => {
      const retryAfter = retryAfterSeconds(req, options.windowMs);
      res.set('Retry-After', String(retryAfter));
      res.status(options.statusCode).json({
        error: 'Too many requests',
        code,
        retryAfter,
      });
    },
  });

  return (req, res, next) => {
    limiter(req, res, (err) => {
      if (!err) return next();

      res.set('Retry-After', '5');
      return res.status(503).json({
        error: 'Rate limiter unavailable',
        code: 'RATE_LIMITER_UNAVAILABLE',
        retryAfter: 5,
      });
    });
  };
}

export const generalLimiter = createRateLimiterFromPolicy(tokenBucketPolicies.global);
export const catalogReadLimiter = createRateLimiterFromPolicy(tokenBucketPolicies.catalog);

export const searchLimiters = [
  createRateLimiterFromPolicy(tokenBucketPolicies.searchBurst),
  createRateLimiterFromPolicy(tokenBucketPolicies.search),
];

export const registerLimiters = [
  createFixedWindowLimiter({
    name: 'register-hourly',
    windowMs: HOUR,
    limit: configuredLimit('RATE_LIMIT_REGISTER_HOURLY_MAX', 5),
  }),
  createFixedWindowLimiter({
    name: 'register-daily',
    windowMs: DAY,
    limit: configuredLimit('RATE_LIMIT_REGISTER_DAILY_MAX', 20),
  }),
];

export const loginLimiter = createFixedWindowLimiter({
  name: 'login',
  windowMs: 15 * MINUTE,
  limit: configuredLimit('RATE_LIMIT_LOGIN_MAX', 20),
});

export const loginFailureLimiter = createFixedWindowLimiter({
  name: 'login-failures',
  windowMs: 15 * MINUTE,
  limit: configuredLimit('RATE_LIMIT_LOGIN_FAILURES_MAX', 5),
  keyGenerator: loginFailureKey,
  skipSuccessfulRequests: true,
  code: 'LOGIN_RATE_LIMITED',
});

export const refreshLimiter = createFixedWindowLimiter({
  name: 'refresh',
  windowMs: 15 * MINUTE,
  limit: configuredLimit('RATE_LIMIT_REFRESH_MAX', 30),
});

export const writeLimiters = [
  createRateLimiterFromPolicy(tokenBucketPolicies.writes),
];

export const streamLimiter = createRateLimiterFromPolicy(tokenBucketPolicies.stream);

export const taskStatusLimiter = createRateLimiterFromPolicy(tokenBucketPolicies.taskStatus);

export const taskPollLimiter = createRateLimiterFromPolicy(tokenBucketPolicies.taskPoll);

export const audioLimiter = createRateLimiterFromPolicy(tokenBucketPolicies.audio);

export const readinessLimiter = createFixedWindowLimiter({
  name: 'readiness',
  windowMs: MINUTE,
  limit: configuredLimit('RATE_LIMIT_READINESS_MAX', 30),
  passOnStoreError: true,
});

export {
  createTokenBucketLimiter,
  createFixedWindowLimiter,
  configuredLimit,
  loginFailureKey,
  ipKey,
  userKey,
  skipReadOnly,
  clearMemoryBuckets,
};
