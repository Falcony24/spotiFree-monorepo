import express from 'express';
import auth from '../middlewares/auth.js';
import * as playlistController from '../controllers/playlistController.js';
import rateLimit from 'express-rate-limit';
import { validate } from '../middlewares/validate.js';
import {
  createPlaylistSchema,
  updatePlaylistSchema,
  playlistParamsSchema,
  playlistTrackParamsSchema,
  addTrackSchema,
  reorderTracksSchema,
} from '../validators/schemas.js';

const router = express.Router();

router.use(auth);

const mutateMax = process.env.NODE_ENV === 'test' ? 100000 : 30;
const mutateLimiter = rateLimit({
  windowMs: 60 * 60 * 1000,
  max: mutateMax,
  keyGenerator: (req) => req.userId,
  standardHeaders: true,
});

router.post('/', mutateLimiter, validate(createPlaylistSchema), playlistController.createPlaylist);
router.put('/:gid', mutateLimiter, validate(playlistParamsSchema), validate(updatePlaylistSchema), playlistController.updatePlaylist);
router.delete('/:gid', mutateLimiter, validate(playlistParamsSchema), playlistController.deletePlaylist);
router.post('/:gid/tracks', mutateLimiter, validate(addTrackSchema), playlistController.addTrack);
router.delete('/:gid/tracks/:track_mbid', mutateLimiter, validate(playlistTrackParamsSchema), playlistController.removeTrack);
router.put('/:gid/tracks', mutateLimiter, validate(reorderTracksSchema), playlistController.reorderTracks);

router.get('/', playlistController.getMyPlaylists);
router.get('/:gid', validate(playlistParamsSchema), playlistController.getPlaylist);

export default router;
