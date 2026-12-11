import express from 'express';
import auth from '../middlewares/auth.js';
import * as playlistController from '../controllers/playlistController.js';
import { writeLimiters } from '../middlewares/rateLimiters.js';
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
router.use(writeLimiters);

router.post('/', validate(createPlaylistSchema), playlistController.createPlaylist);
router.put('/:gid', validate(playlistParamsSchema), validate(updatePlaylistSchema), playlistController.updatePlaylist);
router.delete('/:gid', validate(playlistParamsSchema), playlistController.deletePlaylist);
router.post('/:gid/tracks', validate(addTrackSchema), playlistController.addTrack);
router.delete('/:gid/tracks/:track_mbid', validate(playlistTrackParamsSchema), playlistController.removeTrack);
router.put('/:gid/tracks', validate(reorderTracksSchema), playlistController.reorderTracks);

router.get('/', playlistController.getMyPlaylists);
router.get('/:gid', validate(playlistParamsSchema), playlistController.getPlaylist);

export default router;
