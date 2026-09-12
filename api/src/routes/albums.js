import express from 'express';
import * as albumController from '../controllers/albumController.js';
import { validate } from '../middlewares/validate.js';
import { mbidParamSchema } from '../validators/schemas.js';

const router = express.Router();

router.get('/:mbid', validate(mbidParamSchema), albumController.getAlbum);
router.get('/', albumController.getAlbums);
router.get('/:mbid/tracks', validate(mbidParamSchema), albumController.getAlbumTracks);

export default router;
