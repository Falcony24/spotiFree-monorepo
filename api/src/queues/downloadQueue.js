import Queue from 'bull';
import '../loadEnv.js';

const attempts = parseInt(process.env.DOWNLOAD_ATTEMPTS || '3', 10);

const downloadQueue = new Queue('download', {
  redis: { host: process.env.REDIS_HOST, port: process.env.REDIS_PORT },
  defaultJobOptions: {
    attempts,
    backoff: { type: 'exponential', delay: 5000 },
    removeOnComplete: true,
    removeOnFail: false,
  },
});

export default downloadQueue;