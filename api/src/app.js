import './loadEnv.js';
import express from 'express';
import helmet from'helmet';
import morgan from'morgan';
import sequelize from './config/database.js';
import cors from 'cors';

import authRoutes from'./routes/auth.js';
import playlistRoutes from'./routes/playlists.js';
import searchRoutes from'./routes/search.js';
import trackRoutes from'./routes/tracks.js';
import albumRoutes from './routes/albums.js';
import favoriteRoutes from './routes/favorites.js';
import artistRoutes from './routes/artist.js';
import userRoutes from './routes/users.js';

import errorHandler from'./middlewares/errorHandler.js';
import {
  catalogReadLimiter,
  generalLimiter,
  readinessLimiter,
} from './middlewares/rateLimiters.js';
import { liveness, readiness } from './controllers/healthController.js';
import swaggerUi from 'swagger-ui-express';
import YAML from 'yamljs';
import path from 'path';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const openapiSpec = YAML.load(path.join(__dirname, '../docs/openapi.yaml'));

const app = express();
const trustProxyHops = Number(process.env.TRUST_PROXY_HOPS);

app.set(
  'trust proxy',
  Number.isInteger(trustProxyHops) && trustProxyHops > 0 ? trustProxyHops : false
);

app.use(helmet());
app.use(cors());
if (process.env.NODE_ENV !== 'test') app.use(morgan('combined'));

app.use('/api', generalLimiter);
app.use(express.json({ limit: '32kb' }));
app.use(['/api/search', '/api/albums', '/api/artists'], catalogReadLimiter);

app.use('/api/auth', authRoutes);
app.use('/api/playlists', playlistRoutes);
app.use('/api/favorites', favoriteRoutes);
app.use('/api/search', searchRoutes);
app.use('/api/tracks', trackRoutes);
app.use('/api/albums', albumRoutes);
app.use('/api/artists', artistRoutes);
app.use('/api/me', userRoutes);

app.get('/health', (req, res) => res.send('OK'));
app.get('/health/live', liveness);
app.get('/health/ready', readinessLimiter, readiness);

app.get('/docs/openapi.json', (req, res) => res.json(openapiSpec));
app.use('/docs', swaggerUi.serve, swaggerUi.setup(openapiSpec));

app.use(errorHandler);

const PORT = process.env.PORT || 3000;

if (process.env.NODE_ENV !== 'test') {
  sequelize.authenticate()
    .then(() => {
      console.log('Database connected');
      app.listen(PORT, () => console.log(`Server running on port ${PORT}`));
    })
    .catch(err => {
      console.error('Unable to connect to database:', err);
    });
}

export default app;