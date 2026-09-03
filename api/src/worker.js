import './loadEnv.js';
import downloadQueue from './queues/downloadQueue.js';
import processDownloadJob from './jobs/processDownload.js';
import { initBucket } from './services/storage/minioClient.js';

console.log('Worker starting...');

const concurrency = parseInt(process.env.DOWNLOAD_CONCURRENCY || '2', 10);

initBucket()
  .then(() => console.log('MinIO bucket ready'))
  .catch(err => {
    console.error('Failed to initialize MinIO bucket:', err);
    process.exit(1);
  });

downloadQueue.process('*', concurrency, processDownloadJob);

downloadQueue.on('completed', (job, result) => {
  console.log(`Job ${job.id} completed, result:`, result);
});

downloadQueue.on('failed', (job, err) => {
  console.error(`Job ${job.id} failed:`, err);
});

downloadQueue.on('stalled', (job) => {
  console.warn(`Job ${job.id} stalled, will be retried`);
});

console.log(`Worker started (concurrency ${concurrency}), waiting for jobs...`);
