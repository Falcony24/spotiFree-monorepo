import express from 'express';
import * as searchController from '../controllers/searchController.js';
import { validate } from '../middlewares/validate.js';
import { searchQuerySchema } from '../validators/schemas.js';

const router = express.Router();

router.get('/', validate(searchQuerySchema), searchController.search);

export default router;
