import './loadEnv.js';
import downloadQueue, { moveToDeadLetter } from './queues/downloadQueue.js';
import processDownloadJob from './jobs/processDownload.js';
import { initBucket } from './services/storage/s3Client.js';

console.log('Worker starting...');

const concurrency = parseInt(process.env.DOWNLOAD_CONCURRENCY || '2', 10);

initBucket()
  .then(() => console.log('Storage bucket ready'))
  .catch(err => {
    console.error('Failed to initialize storage bucket:', err);
    process.exit(1);
  });

downloadQueue.process('*', concurrency, processDownloadJob);

downloadQueue.on('completed', (job, result) => {
  console.log(`Job ${job.id} completed, result:`, result);
});

downloadQueue.on('failed', async (job, err) => {
  const attempts = job.opts.attempts || 1;
  const permanentlyFailed = job.attemptsMade >= attempts;

  console.error(
    `Job ${job.id} failed (attempt ${job.attemptsMade}/${attempts}): ${err.message}`
  );

  if (permanentlyFailed) {
    try {
      await moveToDeadLetter(job, err);
    } catch (dlqErr) {
      console.error(`Failed to move job ${job.id} to DLQ:`, dlqErr);
    }
  }
});

downloadQueue.on('stalled', (job) => {
  console.warn(
    `Job ${job.id} stalled (attempt ${job.attemptsMade}); ` +
    'it will be retried once, then moved to the dead-letter queue'
  );
});

downloadQueue.on('progress', (job, progress) => {
  console.log(`Job ${job.id} progress: ${progress}%`);
});

console.log(`Worker started (concurrency ${concurrency}), waiting for jobs...`);
