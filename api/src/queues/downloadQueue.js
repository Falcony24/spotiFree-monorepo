import Queue from 'bull';
import '../loadEnv.js';

const attempts = parseInt(process.env.DOWNLOAD_ATTEMPTS || '3', 10);

const isTest = process.env.NODE_ENV === 'test';

const downloadQueue = new Queue('download', {
  redis: {
    host: process.env.REDIS_HOST,
    port: process.env.REDIS_PORT,
    ...(isTest ? { retryStrategy: (times) => (times > 3 ? null : 100) } : {}),
  },
  defaultJobOptions: {
    attempts,
    backoff: { type: 'exponential', delay: 5000 },
    removeOnComplete: true,
    removeOnFail: false,
  },
});

export default downloadQueue;