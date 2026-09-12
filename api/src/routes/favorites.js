import express from 'express';
import auth from '../middlewares/auth.js';
import rateLimit from 'express-rate-limit';
import * as favoriteController from '../controllers/favoriteController.js';
import { validate } from '../middlewares/validate.js';
import { favoritesQuerySchema, addFavoriteSchema, deleteFavoriteSchema } from '../validators/schemas.js';

const router = express.Router();

router.use(auth);

const mutateMax = process.env.NODE_ENV === 'test' ? 100000 : 30;
const mutateLimiter = rateLimit({
  windowMs: 60 * 60 * 1000,
  max: mutateMax,
  keyGenerator: (req) => req.userId,
  standardHeaders: true,
});

router.get('/', validate(favoritesQuerySchema), favoriteController.getFavorites);
router.post('/', mutateLimiter, validate(addFavoriteSchema), favoriteController.addFavorite);
router.delete('/:id', mutateLimiter, validate(deleteFavoriteSchema), favoriteController.deleteFavorite);

export default router;
