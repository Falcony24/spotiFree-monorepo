import express from 'express';
import auth from '../middlewares/auth.js';
import * as favoriteController from '../controllers/favoriteController.js';
import { writeLimiters } from '../middlewares/rateLimiters.js';
import { validate } from '../middlewares/validate.js';
import { favoritesQuerySchema, addFavoriteSchema, deleteFavoriteSchema } from '../validators/schemas.js';

const router = express.Router();

router.use(auth);
router.use(writeLimiters);

router.get('/', validate(favoritesQuerySchema), favoriteController.getFavorites);
router.post('/', validate(addFavoriteSchema), favoriteController.addFavorite);
router.delete('/:id', validate(deleteFavoriteSchema), favoriteController.deleteFavorite);

export default router;
