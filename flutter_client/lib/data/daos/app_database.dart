import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:synchronized/synchronized.dart';

/// Owns the SQLite connection, schema lifecycle, and a shared write lock.
///
/// DAOs receive an instance of this class and access the underlying
/// [Database] through the [database] getter and [synchronized] helper.
class AppDatabase {
  AppDatabase._(this._databaseFactory, this._databasePath);

  /// Creates the default on-disk database.
  AppDatabase() : this._(databaseFactory, null);

  /// Creates a database backed by a custom [DatabaseFactory] and optional
  /// path override (e.g. `inMemoryDatabasePath`), primarily for tests.
  AppDatabase.withFactory(DatabaseFactory databaseFactory, {String? databasePath})
      : this._(databaseFactory, databasePath);

  final DatabaseFactory _databaseFactory;
  final String? _databasePath;

  Database? _db;
  Future<Database>? _initFuture;
  final Lock _lock = Lock();

  Future<Database> get database async {
    if (_db != null) return _db!;

    if (_initFuture != null) return _initFuture!;
    _initFuture = _initDB().then((db) {
      _db = db;
      return db;
    });
    return _initFuture!;
  }

  /// Serializes concurrent access to the database, matching the historical
  /// `OfflineStorage` behavior of guarding every operation with a single lock.
  Future<T> synchronized<T>(Future<T> Function() action) {
    return _lock.synchronized(action);
  }

  Future<Database> _initDB() async {
    final path = _databasePath ??
        join(await _databaseFactory.getDatabasesPath(), 'spotifree_offline.db');
    return await _databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 4,
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 3) {
            await db.execute('DROP TABLE IF EXISTS playlist_tracks');
            await db.execute('''
              CREATE TABLE playlist_tracks (
                playlist_id TEXT,
                track_id TEXT,
                position INTEGER,
                PRIMARY KEY (playlist_id, track_id)
              )
            ''');
            await db.execute(
                'CREATE INDEX IF NOT EXISTS idx_playlist_tracks_playlist_id ON playlist_tracks(playlist_id)');
          }
          if (oldVersion < 4) {
            await db.execute(
                'ALTER TABLE playlists ADD COLUMN synced INTEGER DEFAULT 1');
          }
        },
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE downloaded_tracks (
              track_id TEXT PRIMARY KEY,
              file_path TEXT NOT NULL,
              title TEXT NOT NULL,
              artist TEXT NOT NULL,
              duration INTEGER,
              downloaded_at INTEGER
            )
          ''');
          await db.execute('''
            CREATE TABLE playlists (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              description TEXT,
              is_public INTEGER NOT NULL,
              server_updated_at INTEGER,
              local_updated_at INTEGER,
              deleted INTEGER DEFAULT 0,
              synced INTEGER DEFAULT 1
            )
          ''');
          await db.execute('''
            CREATE TABLE playlist_tracks (
              playlist_id TEXT,
              track_id TEXT,
              position INTEGER,
              PRIMARY KEY (playlist_id, track_id)
            )
          ''');
          await db.execute('''
            CREATE TABLE liked_tracks (
              favorite_id TEXT,
              track_id TEXT PRIMARY KEY,
              title TEXT,
              artist TEXT,
              duration INTEGER,
              synced INTEGER DEFAULT 1
            )
          ''');
          await db.execute('''
            CREATE TABLE liked_albums (
              favorite_id TEXT,
              album_id TEXT PRIMARY KEY,
              title TEXT,
              artist TEXT,
              synced INTEGER DEFAULT 1
            )
          ''');
          await db.execute('''
            CREATE TABLE liked_artists (
              favorite_id TEXT,
              artist_id TEXT PRIMARY KEY,
              name TEXT,
              sort_name TEXT,
              synced INTEGER DEFAULT 1
            )
          ''');
          await db.execute('''
            CREATE TABLE sync_queue (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              entity_type TEXT NOT NULL,
              action TEXT NOT NULL,
              entity_id TEXT,
              payload TEXT,
              created_at INTEGER NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE liked_album_tracks (
              album_id TEXT NOT NULL,
              track_id TEXT NOT NULL,
              title TEXT NOT NULL,
              artist TEXT NOT NULL,
              duration INTEGER,
              position INTEGER,
              PRIMARY KEY (album_id, track_id)
            )
          ''');

          await db.execute(
              'CREATE INDEX idx_playlists_deleted ON playlists(deleted)');
          await db.execute(
              'CREATE INDEX idx_playlist_tracks_playlist_id ON playlist_tracks(playlist_id)');
          await db.execute(
              'CREATE INDEX idx_liked_tracks_track_id ON liked_tracks(track_id)');
          await db.execute(
              'CREATE INDEX idx_liked_albums_album_id ON liked_albums(album_id)');
          await db.execute(
              'CREATE INDEX idx_liked_artists_artist_id ON liked_artists(artist_id)');
          await db.execute(
              'CREATE INDEX idx_sync_queue_created_at ON sync_queue(created_at)');
          await db.execute(
              'CREATE INDEX idx_liked_album_tracks_album_id ON liked_album_tracks(album_id)');
        },
      ),
    );
  }

  Future<void> clearAll() async {
    await _lock.synchronized(() async {
      final db = await database;
      await db.delete('downloaded_tracks');
      await db.delete('playlists');
      await db.delete('playlist_tracks');
      await db.delete('liked_tracks');
      await db.delete('liked_albums');
      await db.delete('liked_artists');
      await db.delete('sync_queue');
    });
  }
}