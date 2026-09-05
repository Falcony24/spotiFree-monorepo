// Invalidate cached MusicBrainz entities and search results after a data import/reload.
// Usage: npm run cache:clear
import redis, { invalidateMbCache } from '../services/cache/redisClient.js';

try {
  await invalidateMbCache();
} finally {
  await redis.quit();
}
