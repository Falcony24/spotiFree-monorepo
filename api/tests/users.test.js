import request from 'supertest';
import app from '../src/app.js';
import { User } from '../src/models/index.js';
import jwt from 'jsonwebtoken';

let authToken;
let userId;
let userGid;

beforeAll(async () => {
  const user = await User.create({ username: 'meuser', password_hash: 'hash' });
  userId = user.id;
  userGid = user.gid;
  authToken = jwt.sign({ userId }, process.env.JWT_SECRET);
});

afterAll(async () => {
  // user may already be deleted by the DELETE test
  await User.destroy({ where: { id: userId } });
});

describe('User Endpoints (/api/me)', () => {
  it('should return 401 without token', async () => {
    const res = await request(app).get('/api/me');
    expect(res.statusCode).toBe(401);
  });

  it('should return 401 for a token of a deleted user', async () => {
    const ghost = await User.create({ username: 'ghostuser', password_hash: 'hash' });
    const ghostToken = jwt.sign({ userId: ghost.id }, process.env.JWT_SECRET);
    await ghost.destroy();

    const res = await request(app)
      .get('/api/me')
      .set('Authorization', `Bearer ${ghostToken}`);
    expect(res.statusCode).toBe(401);
    expect(res.body.error).toBe('User not found');
  });

  it('should get the current user profile', async () => {
    const res = await request(app)
      .get('/api/me')
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(200);
    expect(res.body.id).toBe(userGid);
    expect(res.body.username).toBe('meuser');
    expect(res.body).toHaveProperty('created_at');
  });

  it('should update the username', async () => {
    const res = await request(app)
      .put('/api/me')
      .set('Authorization', `Bearer ${authToken}`)
      .send({ username: 'meuser_renamed' });
    expect(res.statusCode).toBe(200);
    expect(res.body.username).toBe('meuser_renamed');

    const user = await User.findByPk(userId);
    expect(user.username).toBe('meuser_renamed');
  });

  it('should reject a duplicate username on update', async () => {
    const other = await User.create({ username: 'othertaken', password_hash: 'hash' });
    const res = await request(app)
      .put('/api/me')
      .set('Authorization', `Bearer ${authToken}`)
      .send({ username: 'othertaken' });
    expect(res.statusCode).toBe(500);
    await other.destroy();
  });

  it('should delete the account', async () => {
    const res = await request(app)
      .delete('/api/me')
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(204);

    const user = await User.findByPk(userId);
    expect(user).toBeNull();

    const afterRes = await request(app)
      .get('/api/me')
      .set('Authorization', `Bearer ${authToken}`);
    expect(afterRes.statusCode).toBe(401);
  });
});
