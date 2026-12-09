import sequelize from '../config/database.js';
import redis from '../services/cache/redisClient.js';
import { internalS3Client } from '../services/storage/s3Client.js';

const CHECK_TIMEOUT_MS = 1000;

const withTimeout = (promise, ms) =>
  Promise.race([
    promise,
    new Promise((_, reject) => setTimeout(() => reject(new Error('timeout')), ms)),
  ]);

const checkDb = async () => {
  await sequelize.authenticate();
  return 'ok';
};

const checkRedis = async () => {
  await redis.ping();
  return 'ok';
};

const checkStorage = async () => {
  await internalS3Client.bucketExists(process.env.MINIO_BUCKET || 'audio');
  return 'ok';
};

export const liveness = (req, res) => {
  res.json({ status: 'ok' });
};

export const readiness = async (req, res) => {
  const checks = { db: checkDb, redis: checkRedis, storage: checkStorage };

  const entries = await Promise.all(
    Object.entries(checks).map(async ([name, check]) => {
      try {
        await withTimeout(check(), CHECK_TIMEOUT_MS);
        return [name, 'ok'];
      } catch (err) {
        return [name, `fail: ${err.message}`];
      }
    })
  );

  const results = Object.fromEntries(entries);
  const healthy = Object.values(results).every(v => v === 'ok');

  res.status(healthy ? 200 : 503).json({
    status: healthy ? 'ok' : 'degraded',
    checks: results,
  });
};
