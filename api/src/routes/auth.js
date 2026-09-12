import express from 'express';
import * as authController from '../controllers/authController.js';
import rateLimit from 'express-rate-limit';
import { validate } from '../middlewares/validate.js';
import { registerSchema, loginSchema, refreshSchema } from '../validators/schemas.js';

const router = express.Router();

const authMax = process.env.NODE_ENV === 'test' ? 1000 : 10;
const mutateLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: authMax,
  standardHeaders: true,
  legacyHeaders: false,
});

router.use(mutateLimiter);

router.post('/register', validate(registerSchema), authController.register);
router.post('/login', validate(loginSchema), authController.login);
router.post('/refresh', validate(refreshSchema), authController.refresh);
router.post('/logout', authController.logout);

export default router;
