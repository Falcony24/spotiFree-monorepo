import express from 'express';
import auth from '../middlewares/auth.js';
import * as trackController from '../controllers/trackController.js';
import { downloadAdmissionLimiters } from '../middlewares/downloadAdmission.js';
import {
  audioLimiter,
  streamLimiter,
  taskPollLimiter,
  taskStatusLimiter,
} from '../middlewares/rateLimiters.js';
import { validate } from '../middlewares/validate.js';
import { mbidParamSchema, taskIdParamSchema } from '../validators/schemas.js';

const router = express.Router();

router.use(auth);

router.get(
  '/:mbid/stream',
  validate(mbidParamSchema),
  streamLimiter,
  downloadAdmissionLimiters,
  trackController.stream
);
router.get(
  '/tasks/:taskId',
  validate(taskIdParamSchema),
  taskStatusLimiter,
  taskPollLimiter,
  trackController.getTaskStatus
);
router.get(
  '/:mbid/audio',
  validate(mbidParamSchema),
  audioLimiter,
  downloadAdmissionLimiters,
  trackController.streamAudio
);

export default router;
