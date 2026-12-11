import express from 'express';
import * as authController from '../controllers/authController.js';
import {
  loginFailureLimiter,
  loginLimiter,
  refreshLimiter,
  registerLimiters,
} from '../middlewares/rateLimiters.js';
import { validate } from '../middlewares/validate.js';
import { registerSchema, loginSchema, refreshSchema } from '../validators/schemas.js';

const router = express.Router();

router.post('/register', registerLimiters, validate(registerSchema), authController.register);
router.post('/login', loginLimiter, validate(loginSchema), loginFailureLimiter, authController.login);
router.post('/refresh', refreshLimiter, validate(refreshSchema), authController.refresh);
router.post('/logout', authController.logout);

export default router;
