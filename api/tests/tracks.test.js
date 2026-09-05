import request from 'supertest';
import app from '../src/app.js';
import { User, DownloadTask } from '../src/models/index.js';
import { uploadBuffer, initBucket, internalMinioClient } from '../src/services/storage/minioClient.js';
import jwt from 'jsonwebtoken';

let authToken;
let userId;

const TRACK_MBID = 'd3c4b7e2-8f9a-4b5c-9e2f-3a4b5c6d7e8f'; // fixture recording
const COMPLETED_MBID = '11111111-1111-1111-1111-111111111111'; // fixture recording
const COMPLETED_OBJECT_KEY = `audio/${COMPLETED_MBID}.mp3`;
const AUDIO_PAYLOAD = Buffer.from('fake-mp3-audio-bytes');
const UNKNOWN_MBID = '00000000-0000-0000-0000-000000000000';

beforeAll(async () => {
  const user = await User.create({ username: 'trackuser', password_hash: 'hash' });
  userId = user.id;
  authToken = jwt.sign({ userId }, process.env.JWT_SECRET);

  await initBucket();
  await uploadBuffer(COMPLETED_OBJECT_KEY, AUDIO_PAYLOAD, { 'Content-Type': 'audio/mpeg' });
});

afterAll(async () => {
  await DownloadTask.destroy({ where: { track_mbid: [TRACK_MBID, COMPLETED_MBID] } });
  await User.destroy({ where: { id: userId } });
  await internalMinioClient.removeObject(process.env.MINIO_BUCKET, COMPLETED_OBJECT_KEY).catch(() => {});
});

describe('Track Endpoints', () => {
  describe('authentication', () => {
    it('should return 401 without token', async () => {
      const res = await request(app).get(`/api/tracks/${TRACK_MBID}/stream`);
      expect(res.statusCode).toBe(401);
      expect(res.body.error).toBe('No token provided');
    });

    it('should return 401 with malformed token', async () => {
      const res = await request(app)
        .get(`/api/tracks/${TRACK_MBID}/stream`)
        .set('Authorization', 'Bearer not-a-token');
      expect(res.statusCode).toBe(401);
    });
  });

  describe('GET /api/tracks/:mbid/stream', () => {
    it('should return 404 for unknown recording', async () => {
      const res = await request(app)
        .get(`/api/tracks/${UNKNOWN_MBID}/stream`)
        .set('Authorization', `Bearer ${authToken}`);
      expect(res.statusCode).toBe(404);
      expect(res.body.error).toBe('Track not found');
    });

    it('should create a download task and return 202 pending', async () => {
      const res = await request(app)
        .get(`/api/tracks/${TRACK_MBID}/stream`)
        .set('Authorization', `Bearer ${authToken}`);
      expect(res.statusCode).toBe(202);
      expect(res.body).toHaveProperty('taskId');
      expect(res.body.status).toBe('pending');
    });

    it('should return the same task for concurrent requests (no duplicate jobs)', async () => {
      const [res1, res2] = await Promise.all([
        request(app).get(`/api/tracks/${TRACK_MBID}/stream`).set('Authorization', `Bearer ${authToken}`),
        request(app).get(`/api/tracks/${TRACK_MBID}/stream`).set('Authorization', `Bearer ${authToken}`),
      ]);
      expect(res1.statusCode).toBe(202);
      expect(res2.statusCode).toBe(202);
      expect(res1.body.taskId).toBe(res2.body.taskId);

      const tasks = await DownloadTask.findAll({ where: { track_mbid: TRACK_MBID } });
      expect(tasks).toHaveLength(1);
    });
  });

  describe('GET /api/tracks/tasks/:taskId', () => {
    it('should return task status', async () => {
      const task = await DownloadTask.findOne({ where: { track_mbid: TRACK_MBID } });
      const res = await request(app)
        .get(`/api/tracks/tasks/${task.id}`)
        .set('Authorization', `Bearer ${authToken}`);
      expect(res.statusCode).toBe(200);
      expect(res.body.taskId).toBe(task.id);
      expect(['pending', 'processing', 'completed', 'failed']).toContain(res.body.status);
      expect(res.body).toHaveProperty('progress');
    });

    it('should return 404 for unknown task', async () => {
      const res = await request(app)
        .get('/api/tracks/tasks/999999999')
        .set('Authorization', `Bearer ${authToken}`);
      expect(res.statusCode).toBe(404);
    });
  });

  describe('GET /api/tracks/:mbid/audio', () => {
    it('should return 202 while the task is not completed', async () => {
      const res = await request(app)
        .get(`/api/tracks/${TRACK_MBID}/audio`)
        .set('Authorization', `Bearer ${authToken}`);
      expect(res.statusCode).toBe(202);
      expect(res.body).toHaveProperty('taskId');
    });
  });

  describe('completed downloads', () => {
    beforeAll(async () => {
      await DownloadTask.create({
        track_mbid: COMPLETED_MBID,
        status: 'completed',
        source_url: COMPLETED_OBJECT_KEY,
      });
    });

    it('GET /:mbid/stream should return a presigned stream URL', async () => {
      const res = await request(app)
        .get(`/api/tracks/${COMPLETED_MBID}/stream`)
        .set('Authorization', `Bearer ${authToken}`);
      expect(res.statusCode).toBe(200);
      expect(res.body.streamUrl).toMatch(/^https?:\/\//);
    });

    it('GET /:mbid/audio should stream the stored audio', async () => {
      const res = await request(app)
        .get(`/api/tracks/${COMPLETED_MBID}/audio`)
        .set('Authorization', `Bearer ${authToken}`)
        .buffer(true)
        .parse((res, cb) => {
          const chunks = [];
          res.on('data', (c) => chunks.push(c));
          res.on('end', () => cb(null, Buffer.concat(chunks)));
        });
      expect(res.statusCode).toBe(200);
      expect(res.headers['content-type']).toBe('audio/mpeg');
      expect(res.body.toString()).toBe(AUDIO_PAYLOAD.toString());
    });

    it('GET /:mbid/audio should honor Range requests', async () => {
      const res = await request(app)
        .get(`/api/tracks/${COMPLETED_MBID}/audio`)
        .set('Authorization', `Bearer ${authToken}`)
        .set('Range', 'bytes=0-4')
        .buffer(true)
        .parse((res, cb) => {
          const chunks = [];
          res.on('data', (c) => chunks.push(c));
          res.on('end', () => cb(null, Buffer.concat(chunks)));
        });
      expect(res.statusCode).toBe(200);
      expect(res.body.length).toBe(5);
      expect(res.body.toString()).toBe(AUDIO_PAYLOAD.subarray(0, 5).toString());
    });

    it('GET /tasks/:taskId should include streamUrl when completed', async () => {
      const task = await DownloadTask.findOne({ where: { track_mbid: COMPLETED_MBID } });
      const res = await request(app)
        .get(`/api/tracks/tasks/${task.id}`)
        .set('Authorization', `Bearer ${authToken}`);
      expect(res.statusCode).toBe(200);
      expect(res.body.status).toBe('completed');
      expect(res.body.streamUrl).toMatch(/^https?:\/\//);
    });
  });
});
