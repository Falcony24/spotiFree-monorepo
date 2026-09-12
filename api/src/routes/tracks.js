import express from 'express';
import auth from '../middlewares/auth.js';
import * as trackController from '../controllers/trackController.js';
import { validate } from '../middlewares/validate.js';
import { mbidParamSchema, taskIdParamSchema } from '../validators/schemas.js';

const router = express.Router();

router.use(auth);

router.get('/:mbid/stream', validate(mbidParamSchema), trackController.stream);
router.get('/tasks/:taskId', validate(taskIdParamSchema), trackController.getTaskStatus);
router.get('/:mbid/audio', validate(mbidParamSchema), trackController.streamAudio);

export default router;
