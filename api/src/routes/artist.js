import express from 'express';
import * as artistController from '../controllers/artistController.js';
import { validate } from '../middlewares/validate.js';
import { mbidParamSchema } from '../validators/schemas.js';

const router = express.Router();

router.get('/:mbid', validate(mbidParamSchema), artistController.getArtist);
router.get('/:mbid/albums', validate(mbidParamSchema), artistController.getArtistAlbums);
router.get('/:mbid/tracks', validate(mbidParamSchema), artistController.getArtistTracks);

export default router;
