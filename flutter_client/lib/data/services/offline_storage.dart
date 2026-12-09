import 'package:sqflite/sqflite.dart';
import 'package:spotifree/data/daos/app_database.dart';
import 'package:spotifree/data/daos/downloaded_tracks_dao.dart';
import 'package:spotifree/data/daos/liked_album_dao.dart';
import 'package:spotifree/data/daos/liked_album_tracks_dao.dart';
import 'package:spotifree/data/daos/liked_artist_dao.dart';
import 'package:spotifree/data/daos/liked_track_dao.dart';
import 'package:spotifree/data/daos/playlist_dao.dart';
import 'package:spotifree/data/daos/playlist_download_dao.dart';
import 'package:spotifree/data/daos/sync_queue_dao.dart';
import 'package:spotifree/data/daos/sync_staging_dao.dart';
import 'package:spotifree/models/album.dart';
import 'package:spotifree/models/artist.dart';
import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/models/track.dart';

/// Legacy facade over the granular DAO classes.
///
/// Preserves the historical `OfflineStorage` API so existing consumers and
/// mock-based tests keep working unchanged, while the real persistence
/// logic lives in `lib/data/daos`.
class OfflineStorage {
  static final OfflineStorage _instance = OfflineStorage._(AppDatabase());
  factory OfflineStorage() => _instance;

  /// Creates an isolated storage backed by a custom [DatabaseFactory].
  /// Primarily used by tests to run against an in-memory database.
  /// When [databasePath] is set (e.g. `inMemoryDatabasePath`), it overrides
  /// the default file location.
  factory OfflineStorage.withFactory(
    DatabaseFactory databaseFactory, {
    String? databasePath,
  }) {
    return OfflineStorage._(
      AppDatabase.withFactory(databaseFactory, databasePath: databasePath),
    );
  }

  OfflineStorage._(AppDatabase database)
      : _matrix = _DaoSet.fromDatabase(database);

  final _DaoSet _matrix;

  Future<Database> get database => _matrix.database.database;

  // -- downloaded tracks ---------------------------------------------------
  Future<void> addDownloadedTrack(Track track, String filePath) =>
      _matrix.downloadedTracks.addDownloadedTrack(track, filePath);

  Future<void> removeDownloadedTrack(String trackId) =>
      _matrix.downloadedTracks.removeDownloadedTrack(trackId);

  Future<List<Track>> getDownloadedTracks() =>
      _matrix.downloadedTracks.getDownloadedTracks();

  Future<Map<String, String>> getDownloadedFilePaths() =>
      _matrix.downloadedTracks.getDownloadedFilePaths();

  Future<bool> isTrackDownloaded(String trackId) =>
      _matrix.downloadedTracks.isTrackDownloaded(trackId);

  Future<void> ensureTrackMetadata(Track track) =>
      _matrix.downloadedTracks.ensureTrackMetadata(track);

  // -- playlists -----------------------------------------------------------
  Future<void> insertPlaylist(Playlist playlist) =>
      _matrix.playlist.insertPlaylist(playlist);

  Future<Playlist> createPlaylistLocal(String name,
          {String? description, bool isPublic = false}) =>
      _matrix.playlist.createPlaylistLocal(name,
          description: description, isPublic: isPublic);

  Future<Map<String, dynamic>?> getPlaylistRow(String id) =>
      _matrix.playlist.getPlaylistRow(id);

  Future<bool> hasPendingPlaylistChange(String id) =>
      _matrix.playlist.hasPendingPlaylistChange(id);

  Future<void> markServerSeen(String id, int? serverUpdatedAt) =>
      _matrix.playlist.markServerSeen(id, serverUpdatedAt);

  Future<void> alignTimestampsToServer(String id, int serverUpdatedAt) =>
      _matrix.playlist.alignTimestampsToServer(id, serverUpdatedAt);

  Future<void> updatePlaylistLocal(
    String id, {
    String? name,
    String? description,
    bool? isPublic,
    List<String>? trackIds,
  }) =>
      _matrix.playlist.updatePlaylistLocal(id,
          name: name,
          description: description,
          isPublic: isPublic,
          trackIds: trackIds);

  Future<void> enqueuePlaylistSnapshot(String id) =>
      _matrix.playlist.enqueuePlaylistSnapshot(id);

  Future<List<Playlist>> getAllPlaylists() => _matrix.playlist.getAllPlaylists();

  Future<void> markPlaylistAsDeleted(String id) =>
      _matrix.playlist.markPlaylistAsDeleted(id);

  Future<void> permanentlyDeletePlaylist(String id) =>
      _matrix.playlist.permanentlyDeletePlaylist(id);

  Future<void> savePlaylistTracks(String playlistId, List<Track> tracks) =>
      _matrix.playlist.savePlaylistTracks(playlistId, tracks);

  Future<List<Track>> getPlaylistTracks(String playlistId) =>
      _matrix.playlist.getPlaylistTracks(playlistId);

  // -- liked tracks --------------------------------------------------------
  Future<void> addLikedTrack(String favoriteId, Track track) =>
      _matrix.likedTrack.addLikedTrack(favoriteId, track);

  Future<void> removeLikedTrack(String favoriteId) =>
      _matrix.likedTrack.removeLikedTrack(favoriteId);

  Future<List<Map<String, dynamic>>> getLikedTracks() =>
      _matrix.likedTrack.getLikedTracks();

  Future<bool> isTrackLiked(String trackId) =>
      _matrix.likedTrack.isTrackLiked(trackId);

  Future<String?> getFavoriteIdForTrack(String trackId) =>
      _matrix.likedTrack.getFavoriteIdForTrack(trackId);

  // -- liked albums --------------------------------------------------------
  Future<void> addLikedAlbum(String favoriteId, Album album) =>
      _matrix.likedAlbum.addLikedAlbum(favoriteId, album);

  Future<void> removeLikedAlbum(String albumId) =>
      _matrix.likedAlbum.removeLikedAlbum(albumId);

  Future<List<Album>> getLikedAlbums() => _matrix.likedAlbum.getLikedAlbums();

  Future<String?> getFavoriteIdForAlbum(String albumId) =>
      _matrix.likedAlbum.getFavoriteIdForAlbum(albumId);

  Future<bool> isAlbumLiked(String albumId) =>
      _matrix.likedAlbum.isAlbumLiked(albumId);

  // -- liked artists -------------------------------------------------------
  Future<void> addLikedArtist(String favoriteId, Artist artist) =>
      _matrix.likedArtist.addLikedArtist(favoriteId, artist);

  Future<void> removeLikedArtist(String artistId) =>
      _matrix.likedArtist.removeLikedArtist(artistId);

  Future<List<Artist>> getLikedArtists() => _matrix.likedArtist.getLikedArtists();

  Future<String?> getFavoriteIdForArtist(String artistId) =>
      _matrix.likedArtist.getFavoriteIdForArtist(artistId);

  Future<dynamic> isArtistLiked(String artistId) =>
      _matrix.likedArtist.isArtistLiked(artistId);

  // -- sync queue ----------------------------------------------------------
  Future<void> addToSyncQueue(String entityType, String action,
          String? entityId,
          {String? payload}) =>
      _matrix.syncQueue.addToSyncQueue(entityType, action, entityId,
          payload: payload);

  Future<List<Map<String, dynamic>>> getPendingSyncItems({
    int? maxAttempts,
    Duration? backoffBase,
    DateTime? now,
  }) =>
      _matrix.syncQueue.getPendingSyncItems(
          maxAttempts: maxAttempts, backoffBase: backoffBase, now: now);

  Future<List<Map<String, dynamic>>> getFailedSyncItems(int maxAttempts) =>
      _matrix.syncQueue.getFailedSyncItems(maxAttempts);

  Future<void> recordSyncFailure(int id, String error) =>
      _matrix.syncQueue.recordSyncFailure(id, error);

  Future<void> resetSyncAttempts(int id) =>
      _matrix.syncQueue.resetSyncAttempts(id);

  Future<void> removeSyncItem(int id) => _matrix.syncQueue.removeSyncItem(id);

  // -- sync staging --------------------------------------------------------
  Future<void> stageForSync(String table) =>
      _matrix.syncStaging.stageForSync(table);

  Future<void> removeStaleAfterSync(String table, String idColumn) =>
      _matrix.syncStaging.removeStaleAfterSync(table, idColumn);

  // -- liked album tracks --------------------------------------------------
  Future<void> saveLikedAlbumTracks(String albumId, List<Track> tracks) =>
      _matrix.likedAlbumTracks.saveLikedAlbumTracks(albumId, tracks);

  Future<List<Track>> getLikedAlbumTracks(String albumId) =>
      _matrix.likedAlbumTracks.getLikedAlbumTracks(albumId);

  Future<void> removeLikedAlbumTracks(String albumId) =>
      _matrix.likedAlbumTracks.removeLikedAlbumTracks(albumId);

  // -- playlist downloads --------------------------------------------------
  Future<void> setPlaylistDownload({
    required String playlistId,
    required int totalTracks,
    required int downloadedTracks,
    required String status,
  }) =>
      _matrix.playlistDownload.setPlaylistDownload(
        playlistId: playlistId,
        totalTracks: totalTracks,
        downloadedTracks: downloadedTracks,
        status: status,
      );

  Future<void> incrementPlaylistDownloadedCount(String playlistId) =>
      _matrix.playlistDownload.incrementDownloadedCount(playlistId);

  Future<Map<String, dynamic>?> getPlaylistDownload(String playlistId) =>
      _matrix.playlistDownload.getPlaylistDownload(playlistId);

  Future<List<Map<String, dynamic>>> getAllPlaylistDownloads() =>
      _matrix.playlistDownload.getAllPlaylistDownloads();

  Future<void> deletePlaylistDownload(String playlistId) =>
      _matrix.playlistDownload.deletePlaylistDownload(playlistId);

  // -- lifecycle -----------------------------------------------------------
  Future<void> clearAll() => _matrix.database.clearAll();
}

class _DaoSet {
  _DaoSet({
    required this.database,
    required this.downloadedTracks,
    required this.playlist,
    required this.likedTrack,
    required this.likedAlbum,
    required this.likedArtist,
    required this.syncQueue,
    required this.syncStaging,
    required this.likedAlbumTracks,
    required this.playlistDownload,
  });

  factory _DaoSet.fromDatabase(AppDatabase database) {
    final syncQueue = SyncQueueDao(database);
    final downloadedTracks = DownloadedTracksDao(database);
    return _DaoSet(
      database: database,
      downloadedTracks: downloadedTracks,
      playlist: PlaylistDao(
        database,
        syncQueueDao: syncQueue,
        downloadedTracksDao: downloadedTracks,
      ),
      likedTrack: LikedTrackDao(database),
      likedAlbum: LikedAlbumDao(database),
      likedArtist: LikedArtistDao(database),
      syncQueue: syncQueue,
      syncStaging: SyncStagingDao(database),
      likedAlbumTracks: LikedAlbumTracksDao(database),
      playlistDownload: PlaylistDownloadDao(database),
    );
  }

  final AppDatabase database;
  final DownloadedTracksDao downloadedTracks;
  final PlaylistDao playlist;
  final LikedTrackDao likedTrack;
  final LikedAlbumDao likedAlbum;
  final LikedArtistDao likedArtist;
  final SyncQueueDao syncQueue;
  final SyncStagingDao syncStaging;
  final LikedAlbumTracksDao likedAlbumTracks;
  final PlaylistDownloadDao playlistDownload;
}