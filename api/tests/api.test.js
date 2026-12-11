import request from 'supertest';
import app from '../src/app.js';
import { User } from '../src/models/index.js';
import jwt from 'jsonwebtoken';

let authToken;
let userId;

beforeAll(async () => {
  const user = await User.create({ username: 'apiuser', password_hash: 'hash' });
  userId = user.id;
  authToken = jwt.sign({ userId }, process.env.JWT_SECRET);
});

afterAll(async () => {
  await User.destroy({ where: { id: userId } });
});

describe('Health checks', () => {
  it('GET /health/live returns ok', async () => {
    const res = await request(app).get('/health/live');
    expect(res.statusCode).toBe(200);
    expect(res.body.status).toBe('ok');
  });

  it('GET /health/ready reports all dependencies', async () => {
    const res = await request(app).get('/health/ready');
    expect(res.body).toHaveProperty('checks.db');
    expect(res.body).toHaveProperty('checks.redis');
    expect(res.body).toHaveProperty('checks.storage');
    expect(res.body.checks.db).toBe('ok');
    expect(res.body.checks.redis).toBe('ok');
    expect(res.body.checks.storage).toBe('ok');
    expect(res.statusCode).toBe(200);
    expect(res.body.status).toBe('ok');
  });
});

describe('Rate limiting', () => {
  it('applies RateLimit headers to /api routes', async () => {
    const res = await request(app).get('/api/search?q=test');
    expect(res.headers).toHaveProperty('ratelimit');
    expect(res.headers).toHaveProperty('ratelimit-policy');
  });
});

describe('Validation middleware', () => {
  it('returns 400 with details for invalid search params', async () => {
    const res = await request(app)
      .get('/api/search?q=test&type=bogus')
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(400);
    expect(res.body.error).toBe('Invalid type parameter');
    expect(res.body.details[0].field).toBe('query.type');
  });

  it('rejects register with missing password and details array', async () => {
    const res = await request(app)
      .post('/api/auth/register')
      .send({ username: 'onlyname' });
    expect(res.statusCode).toBe(400);
    expect(res.body.error).toBe('username and password required');
    expect(Array.isArray(res.body.details)).toBe(true);
  });

  it('rejects non-uuid mbid params', async () => {
    const res = await request(app)
      .get('/api/albums/not-a-uuid')
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(400);
  });

  it('rejects invalid favorite type', async () => {
    const res = await request(app)
      .get('/api/favorites?type=bogus')
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(400);
    expect(res.body.error).toBe('Invalid or missing type parameter');
  });

  it('rejects playlist creation without name', async () => {
    const res = await request(app)
      .post('/api/playlists')
      .set('Authorization', `Bearer ${authToken}`)
      .send({ description: 'no name' });
    expect(res.statusCode).toBe(400);
  });

  it('rejects non-numeric taskId', async () => {
    const res = await request(app)
      .get('/api/tracks/tasks/abc')
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(400);
  });
});

describe('OpenAPI docs', () => {
  it('serves the raw spec at /docs/openapi.json', async () => {
    const res = await request(app).get('/docs/openapi.json');
    expect(res.statusCode).toBe(200);
    expect(res.body.openapi).toBe('3.0.3');
    expect(res.body.paths).toHaveProperty('/auth/register');
    expect(res.body.paths).toHaveProperty('/health/ready');
  });

  it('serves swagger UI at /docs', async () => {
    const res = await request(app).get('/docs/');
    expect(res.statusCode).toBe(200);
    expect(res.text).toContain('swagger-ui');
  });
});
