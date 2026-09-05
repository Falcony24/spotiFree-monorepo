import Queue from 'bull';
import '../loadEnv.js';

const attempts = parseInt(process.env.DOWNLOAD_ATTEMPTS || '3', 10);
const timeout = parseInt(process.env.DOWNLOAD_JOB_TIMEOUT_MS || '600000', 10); // 10 min hard kill

const isTest = process.env.NODE_ENV === 'test';

const redis = {
  host: process.env.REDIS_HOST,
  port: process.env.REDIS_PORT,
  // in tests, give up quickly instead of retrying forever
  ...(isTest ? { retryStrategy: (times) => (times > 3 ? null : 100) } : {}),
};

const DEFAULT_JOB_OPTIONS = {
  attempts,
  timeout,
  backoff: { type: 'downloadBackoff' },
  removeOnComplete: false, // keep finished jobs so task status/history stays available
  removeOnFail: false,
};

const QUEUE_SETTINGS = {
  stalledInterval: 30 * 1000, // detect a stuck worker within 30s
  maxStalledCount: 1, // second stall permanently fails the job (-> DLQ)
  backoffStrategies: {
    // custom capped exponential backoff: 5s, 10s, 20s, ... up to 60s
    downloadBackoff: (attemptsMade) => Math.min(5000 * 2 ** attemptsMade, 60000),
  },
};

// exported for tests/introspection
export const queueConfig = {
  defaultJobOptions: DEFAULT_JOB_OPTIONS,
  settings: QUEUE_SETTINGS,
};

const downloadQueue = new Queue('download', {
  redis,
  settings: QUEUE_SETTINGS,
  defaultJobOptions: DEFAULT_JOB_OPTIONS,
});

// Dead-letter queue: jobs land here after exhausting retries or repeated stalls
export const deadLetterQueue = new Queue('download-dlq', {
  redis,
  defaultJobOptions: { removeOnComplete: false, removeOnFail: false },
});

export async function moveToDeadLetter(job, reason) {
  const dlqJobId = `dlq:${job.id}`;
  if (await deadLetterQueue.getJob(dlqJobId)) return; // already recorded
  await deadLetterQueue.add(
    {
      originalJobId: job.id,
      data: job.data,
      attemptsMade: job.attemptsMade,
      reason: String(reason?.message || reason),
      stacktrace: job.stacktrace,
      failedAt: new Date().toISOString(),
    },
    { jobId: dlqJobId }
  );
  console.warn(`Job ${job.id} moved to dead-letter queue: ${reason}`);
}

export default downloadQueue;
