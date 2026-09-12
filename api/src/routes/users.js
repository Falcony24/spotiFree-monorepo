import express from 'express';
import auth from '../middlewares/auth.js';
import * as userController from '../controllers/userController.js';
import { validate } from '../middlewares/validate.js';
import { updateProfileSchema } from '../validators/schemas.js';

const router = express.Router();

router.use(auth);

router.get('', userController.getCurrentUser);
router.put('', validate(updateProfileSchema), userController.updateProfile);
router.delete('', userController.deleteAccount);

export default router;
