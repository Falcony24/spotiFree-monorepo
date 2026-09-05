import request from 'supertest';
import app from '../src/app.js';
import { User, Playlist, PlaylistTrack } from '../src/models/index.js';
import jwt from 'jsonwebtoken';

let authToken;
let userId;

beforeAll(async () => {
  const user = await User.create({ username: 'playlistuser', password_hash: 'hash' });
  userId = user.id;
  authToken = jwt.sign({ userId }, process.env.JWT_SECRET);
});

beforeEach(async () => {
  const playlists = await Playlist.findAll({ where: { user_id: userId } });
  for (const p of playlists) {
    await PlaylistTrack.destroy({ where: { playlist_id: p.id } });
    await p.destroy();
  }
});

afterAll(async () => {
  await User.destroy({ where: { id: userId } });
});

describe('Playlist Endpoints', () => {
  it('should create a playlist', async () => {
    const res = await request(app)
      .post('/api/playlists')
      .set('Authorization', `Bearer ${authToken}`)
      .send({ name: 'My Playlist', description: 'Test', is_public: false });
    expect(res.statusCode).toBe(201);
    expect(res.body).toHaveProperty('id');
    expect(res.body.name).toBe('My Playlist');
  });

  it('should get user playlists', async () => {
    const playlist = await Playlist.create({ user_id: userId, name: 'Playlist1' });
    const res = await request(app)
      .get('/api/playlists')
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(200);
    expect(res.body.data.length).toBe(1);
    expect(res.body.data[0].name).toBe('Playlist1');
    expect(res.body.data[0].id).toBe(playlist.gid); 
  });

  it('should get a single playlist', async () => {
    const playlist = await Playlist.create({ user_id: userId, name: 'Playlist1' });
    const res = await request(app)
      .get(`/api/playlists/${playlist.gid}`)
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(200);
    expect(res.body.playlist.name).toBe('Playlist1');
    expect(res.body.playlist.id).toBe(playlist.gid);
  });

  it('should update a playlist', async () => {
    const playlist = await Playlist.create({ user_id: userId, name: 'Old Name' });
    const res = await request(app)
      .put(`/api/playlists/${playlist.gid}`)
      .set('Authorization', `Bearer ${authToken}`)
      .send({ name: 'New Name' });
    expect(res.statusCode).toBe(200);
    expect(res.body.name).toBe('New Name');
    expect(res.body.id).toBe(playlist.gid);
  });

  it('should delete a playlist', async () => {
    const playlist = await Playlist.create({ user_id: userId, name: 'ToDelete' });
    const res = await request(app)
      .delete(`/api/playlists/${playlist.gid}`)
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(204);
    const deleted = await Playlist.findByPk(playlist.id);
    expect(deleted).toBeNull();
  });

  it('should return 404 for unknown playlist', async () => {
    const res = await request(app)
      .get('/api/playlists/00000000-0000-0000-0000-000000000000')
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(404);
  });

  it('should return 403 when accessing another user\'s private playlist', async () => {
    const other = await User.create({ username: 'otherplaylistuser', password_hash: 'hash' });
    const foreign = await Playlist.create({ user_id: other.id, name: 'Foreign', is_public: false });

    const res = await request(app)
      .get(`/api/playlists/${foreign.gid}`)
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(403);

    await foreign.destroy();
    await other.destroy();
  });

  it('should allow reading another user\'s public playlist', async () => {
    const other = await User.create({ username: 'otherpublicuser', password_hash: 'hash' });
    const foreign = await Playlist.create({ user_id: other.id, name: 'ForeignPublic', is_public: true });

    const res = await request(app)
      .get(`/api/playlists/${foreign.gid}`)
      .set('Authorization', `Bearer ${authToken}`);
    expect(res.statusCode).toBe(200);
    expect(res.body.playlist.name).toBe('ForeignPublic');

    await foreign.destroy();
    await other.destroy();
  });

  describe('playlist tracks', () => {
    const TRACK_MBID = 'd3c4b7e2-8f9a-4b5c-9e2f-3a4b5c6d7e8f'; // fixture recording

    it('should add a track with auto-incremented position', async () => {
      const playlist = await Playlist.create({ user_id: userId, name: 'WithTracks' });

      const res = await request(app)
        .post(`/api/playlists/${playlist.gid}/tracks`)
        .set('Authorization', `Bearer ${authToken}`)
        .send({ track_mbid: TRACK_MBID });
      expect(res.statusCode).toBe(201);
      expect(res.body.track_mbid).toBe(TRACK_MBID);
      expect(res.body.position).toBe(1);

      const detail = await request(app)
        .get(`/api/playlists/${playlist.gid}`)
        .set('Authorization', `Bearer ${authToken}`);
      expect(detail.body.tracks).toHaveLength(1);
      expect(detail.body.tracks[0].track.id).toBe(TRACK_MBID);
      expect(detail.body.tracks[0].track.title).toBe('Test Track');
      expect(detail.body.tracks[0].track.artist).toBe('Test Artist');
    });

    it('should return 404 when adding a track that does not exist in MusicBrainz', async () => {
      const playlist = await Playlist.create({ user_id: userId, name: 'BadTrack' });

      const res = await request(app)
        .post(`/api/playlists/${playlist.gid}/tracks`)
        .set('Authorization', `Bearer ${authToken}`)
        .send({ track_mbid: '00000000-0000-0000-0000-000000000000' });
      expect(res.statusCode).toBe(404);
    });

    it('should insert a track at an explicit position and shift others', async () => {
      const playlist = await Playlist.create({ user_id: userId, name: 'Positions' });
      await PlaylistTrack.create({ playlist_id: playlist.id, track_mbid: TRACK_MBID, position: 1 });

      const res = await request(app)
        .post(`/api/playlists/${playlist.gid}/tracks`)
        .set('Authorization', `Bearer ${authToken}`)
        .send({ track_mbid: '11111111-1111-1111-1111-111111111111', position: 1 });
      expect(res.statusCode).toBe(201);

      const tracks = await PlaylistTrack.findAll({
        where: { playlist_id: playlist.id },
        order: [['position', 'ASC']],
      });
      expect(tracks[0].track_mbid).toBe('11111111-1111-1111-1111-111111111111');
      expect(tracks[1].track_mbid).toBe(TRACK_MBID);
      expect(tracks[1].position).toBe(2);
    });

    it('should remove a track and close the position gap', async () => {
      const playlist = await Playlist.create({ user_id: userId, name: 'ToRemove' });
      await PlaylistTrack.create({ playlist_id: playlist.id, track_mbid: TRACK_MBID, position: 1 });
      await PlaylistTrack.create({ playlist_id: playlist.id, track_mbid: '22222222-2222-2222-2222-222222222222', position: 2 });

      const res = await request(app)
        .delete(`/api/playlists/${playlist.gid}/tracks/${TRACK_MBID}`)
        .set('Authorization', `Bearer ${authToken}`);
      expect(res.statusCode).toBe(204);

      const tracks = await PlaylistTrack.findAll({ where: { playlist_id: playlist.id } });
      expect(tracks).toHaveLength(1);
      expect(tracks[0].track_mbid).toBe('22222222-2222-2222-2222-222222222222');
      expect(tracks[0].position).toBe(1);
    });

    it('should return 404 when removing a track that is not in the playlist', async () => {
      const playlist = await Playlist.create({ user_id: userId, name: 'NoTrack' });
      const res = await request(app)
        .delete(`/api/playlists/${playlist.gid}/tracks/${TRACK_MBID}`)
        .set('Authorization', `Bearer ${authToken}`);
      expect(res.statusCode).toBe(404);
    });

    it('should reject modifying another user\'s playlist', async () => {
      const other = await User.create({ username: 'foreignowner', password_hash: 'hash' });
      const foreign = await Playlist.create({ user_id: other.id, name: 'ForeignMutate' });

      const res = await request(app)
        .post(`/api/playlists/${foreign.gid}/tracks`)
        .set('Authorization', `Bearer ${authToken}`)
        .send({ track_mbid: TRACK_MBID });
      expect(res.statusCode).toBe(403);

      await foreign.destroy();
      await other.destroy();
    });

    it('should reorder tracks', async () => {
      const playlist = await Playlist.create({ user_id: userId, name: 'Reorder' });
      await PlaylistTrack.create({ playlist_id: playlist.id, track_mbid: TRACK_MBID, position: 1 });
      await PlaylistTrack.create({ playlist_id: playlist.id, track_mbid: '33333333-3333-3333-3333-333333333333', position: 2 });

      const res = await request(app)
        .put(`/api/playlists/${playlist.gid}/tracks`)
        .set('Authorization', `Bearer ${authToken}`)
        .send([
          { track_mbid: '33333333-3333-3333-3333-333333333333', position: 1 },
          { track_mbid: TRACK_MBID, position: 2 },
        ]);
      expect(res.statusCode).toBe(200);
      expect(res.body.tracks[0].track_mbid).toBe('33333333-3333-3333-3333-333333333333');

      const tracks = await PlaylistTrack.findAll({
        where: { playlist_id: playlist.id },
        order: [['position', 'ASC']],
      });
      expect(tracks.map(t => t.track_mbid)).toEqual([
        '33333333-3333-3333-3333-333333333333',
        TRACK_MBID,
      ]);
    });

    it('should return 400 for invalid reorder payload', async () => {
      const playlist = await Playlist.create({ user_id: userId, name: 'BadReorder' });
      const res = await request(app)
        .put(`/api/playlists/${playlist.gid}/tracks`)
        .set('Authorization', `Bearer ${authToken}`)
        .send({ not: 'an array' });
      expect(res.statusCode).toBe(400);
    });

    it('should return 400 when reordering tracks that do not exist', async () => {
      const playlist = await Playlist.create({ user_id: userId, name: 'GhostTracks' });
      const res = await request(app)
        .put(`/api/playlists/${playlist.gid}/tracks`)
        .set('Authorization', `Bearer ${authToken}`)
        .send([{ track_mbid: '00000000-0000-0000-0000-000000000000', position: 1 }]);
      expect(res.statusCode).toBe(400);
    });
  });
});