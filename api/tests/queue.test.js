import downloadQueue, { deadLetterQueue, moveToDeadLetter, queueConfig } from '../src/queues/downloadQueue.js';

afterAll(async () => {
  await downloadQueue.pause(true);
  await downloadQueue.obliterate({ force: true }).catch(() => {});
  await deadLetterQueue.obliterate({ force: true }).catch(() => {});
  await deadLetterQueue.close();
});

describe('Download queue configuration', () => {
  it('keeps completed and failed jobs for history', () => {
    expect(queueConfig.defaultJobOptions.removeOnComplete).toBe(false);
    expect(queueConfig.defaultJobOptions.removeOnFail).toBe(false);
  });

  it('has a job timeout configured', () => {
    const timeout = queueConfig.defaultJobOptions.timeout;
    expect(typeof timeout).toBe('number');
    expect(timeout).toBeGreaterThan(0);
  });

  it('uses the custom capped exponential backoff strategy', () => {
    expect(queueConfig.defaultJobOptions.backoff.type).toBe('downloadBackoff');
    const strategy = queueConfig.settings.backoffStrategies.downloadBackoff;
    expect(strategy(0)).toBe(5000);
    expect(strategy(1)).toBe(10000);
    expect(strategy(10)).toBe(60000); // capped
  });

  it('recovers from stalled workers quickly', () => {
    expect(queueConfig.settings.stalledInterval).toBeLessThanOrEqual(30000);
    expect(queueConfig.settings.maxStalledCount).toBe(1);
  });
});

describe('Dead-letter queue', () => {
  it('moves a failed job to the DLQ exactly once', async () => {
    const job = await downloadQueue.add({ trackMbid: 'q-test-1', taskId: 1234 });
    job.attemptsMade = job.opts.attempts;
    job.stacktrace = ['Error: boom'];

    await moveToDeadLetter(job, new Error('boom'));
    await moveToDeadLetter(job, new Error('boom')); // must not duplicate

    const dlqJobs = await deadLetterQueue.getJobs(['waiting']);
    expect(dlqJobs).toHaveLength(1);
    expect(dlqJobs[0].data.originalJobId).toBe(job.id);

    const stored = await deadLetterQueue.getJob(`dlq:${job.id}`);
    expect(stored.data.data.trackMbid).toBe('q-test-1');
    expect(stored.data.reason).toBe('boom');

    await downloadQueue.removeJobs(job.id);
  });
});
