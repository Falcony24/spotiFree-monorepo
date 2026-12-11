import express from 'express';
import request from 'supertest';
import { jest } from '@jest/globals';

const findOne = jest.fn();
const getJobCounts = jest.fn();

jest.unstable_mockModule('../src/models/index.js', () => ({
  DownloadTask: { findOne },
}));

jest.unstable_mockModule('../src/queues/downloadQueue.js', () => ({
  default: { getJobCounts },
}));

jest.unstable_mockModule('../src/services/cache/redisClient.js', () => ({
  default: { call: jest.fn() },
}));

const { downloadAdmissionLimiters } = await import('../src/middlewares/downloadAdmission.js');

function createTestApp() {
  const app = express();
  app.use((req, res, next) => {
    req.userId = 1;
    next();
  });
  app.get('/:mbid', downloadAdmissionLimiters, (req, res) => res.json({ ok: true }));
  return app;
}

describe('Download admission', () => {
  beforeEach(() => {
    findOne.mockReset();
    getJobCounts.mockReset();
  });

  it('lets an existing task bypass queue capacity and download quotas', async () => {
    findOne.mockResolvedValue({ status: 'completed' });
    const res = await request(createTestApp()).get('/track-id');

    expect(res.statusCode).toBe(200);
    expect(getJobCounts).not.toHaveBeenCalled();
    expect(findOne).toHaveBeenCalledTimes(1);
  });

  it('rejects new work when the global backlog is full', async () => {
    findOne.mockResolvedValue(null);
    getJobCounts.mockResolvedValue({ waiting: 100000, delayed: 0 });
    const res = await request(createTestApp()).get('/track-id');

    expect(res.statusCode).toBe(503);
    expect(res.body.code).toBe('DOWNLOAD_QUEUE_FULL');
    expect(res.headers['retry-after']).toBe('60');
  });

  it('allows new work with capacity and reuses the task lookup', async () => {
    findOne.mockResolvedValue(null);
    getJobCounts.mockResolvedValue({ waiting: 0, delayed: 0 });
    const res = await request(createTestApp()).get('/track-id');

    expect(res.statusCode).toBe(200);
    expect(findOne).toHaveBeenCalledTimes(1);
    expect(getJobCounts).toHaveBeenCalledTimes(1);
  });

  it('counts delayed jobs toward the backlog', async () => {
    findOne.mockResolvedValue(null);
    getJobCounts.mockResolvedValue({ waiting: 0, delayed: 100000 });
    const res = await request(createTestApp()).get('/track-id');

    expect(res.statusCode).toBe(503);
    expect(res.body.code).toBe('DOWNLOAD_QUEUE_FULL');
  });

  it('treats a failed task as new work', async () => {
    findOne.mockResolvedValue({ status: 'failed' });
    getJobCounts.mockResolvedValue({ waiting: 100000, delayed: 0 });
    const res = await request(createTestApp()).get('/track-id');

    expect(res.statusCode).toBe(503);
    expect(res.body.code).toBe('DOWNLOAD_QUEUE_FULL');
  });
});
