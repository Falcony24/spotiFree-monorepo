import './src/config/database.js';
import User from './src/models/User.js';
import RefreshToken from './src/models/RefreshToken.js';
import Playlist from './src/models/Playlist.js';
import PlaylistTrack from './src/models/PlaylistTrack.js';
import DownloadTask from './src/models/DownloadTask.js';
import FavoriteTrack from './src/models/FavoriteTrack.js';
import FavoriteAlbum from './src/models/FavoriteAlbum.js';
import FavoriteArtist from './src/models/FavoriteArtist.js';

// Only sync app-owned tables. 
// MusicBrainz tables are managed by the DB import scripts 
// and must never be force-synced (would destroy imported data).
beforeAll(async () => {
  await User.sync({ force: true });
  await RefreshToken.sync({ force: true });
  await Playlist.sync({ force: true });
  await PlaylistTrack.sync({ force: true });
  await DownloadTask.sync({ force: true });
  await FavoriteArtist.sync({ force: true });
  await FavoriteAlbum.sync({ force: true });
  await FavoriteTrack.sync({ force: true });
});

afterAll(async () => {
  try {
    const { default: redis } = await import('./src/services/cache/redisClient.js');
    redis.disconnect();
  } catch { /* not used by this suite */ }
  try {
    const { default: downloadQueue } = await import('./src/queues/downloadQueue.js');
    await downloadQueue.close();
  } catch { /* not used by this suite */ }
});
