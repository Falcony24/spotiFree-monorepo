import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/utils/constants.dart';

abstract class IPlaylistRepository {
  Future<List<Playlist>> getPlaylists({required DataSource source, int limit = 20, int offset = 0, bool forceRefresh = false});
  Future<Playlist> createPlaylist(String name, {String? description, bool isPublic = false, DataSource source = DataSource.remote});
  Future<void> deletePlaylist(String playlistId, {DataSource source = DataSource.remote});
  Future<Playlist> updatePlaylist(String playlistId, {String? name, String? description, bool? isPublic, DataSource source = DataSource.remote});
  Future<Map<String, dynamic>> getPlaylistDetail(String playlistId, {required DataSource source});
  Future<void> addTrackToPlaylist(String playlistId, String trackMbid, {DataSource source = DataSource.remote});
  Future<void> removeTrackFromPlaylist(String playlistId, String trackMbid, {DataSource source = DataSource.remote});
}
