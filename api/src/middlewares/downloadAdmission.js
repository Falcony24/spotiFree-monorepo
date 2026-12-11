import { DownloadTask } from '../models/index.js';
import downloadQueue from '../queues/downloadQueue.js';
import { configuredLimit, createFixedWindowLimiter, userKey } from './rateLimiters.js';

const MINUTE = 60 * 1000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

const maxWaiting = configuredLimit('DOWNLOAD_QUEUE_MAX_WAITING', 25);
const configuredRetryAfter = Number(process.env.DOWNLOAD_QUEUE_RETRY_AFTER_SECONDS);
const queueRetryAfter = Number.isInteger(configuredRetryAfter) && configuredRetryAfter > 0
  ? configuredRetryAfter
  : 60;

function getTask(req) {
  if (!req.downloadTaskLookup) {
    req.downloadTaskLookup = DownloadTask.findOne({
      where: { track_mbid: req.params.mbid },
    });
  }
  return req.downloadTaskLookup;
}

async function skipExistingTask(req) {
  const task = await getTask(req);
  return Boolean(task && task.status !== 'failed');
}

async function downloadQueueGuard(req, res, next) {
  try {
    if (await skipExistingTask(req)) return next();

    const counts = await downloadQueue.getJobCounts();
    const backlog = (counts.waiting || 0) + (counts.delayed || 0);
    if (backlog < maxWaiting) return next();

    res.set('Retry-After', String(queueRetryAfter));
    return res.status(503).json({
      error: 'Download queue is full',
      code: 'DOWNLOAD_QUEUE_FULL',
      retryAfter: queueRetryAfter,
    });
  } catch (err) {
    return next(err);
  }
}

export const downloadAdmissionLimiters = [
  downloadQueueGuard,
  createFixedWindowLimiter({
    name: 'download-hourly',
    windowMs: HOUR,
    limit: configuredLimit('RATE_LIMIT_DOWNLOAD_HOURLY_MAX', 20),
    keyGenerator: userKey,
    skip: skipExistingTask,
    code: 'DOWNLOAD_QUOTA_EXCEEDED',
  }),
  createFixedWindowLimiter({
    name: 'download-daily',
    windowMs: DAY,
    limit: configuredLimit('RATE_LIMIT_DOWNLOAD_DAILY_MAX', 50),
    keyGenerator: userKey,
    skip: skipExistingTask,
    code: 'DOWNLOAD_QUOTA_EXCEEDED',
  }),
];
