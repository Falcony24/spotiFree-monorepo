import 'package:spotifree/data/services/offline_storage.dart';
import 'package:spotifree/domain/repositories/i_playlist_repository.dart';
import 'package:spotifree/data/services/playlists_service.dart';
import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/models/track.dart';
import 'package:spotifree/utils/constants.dart';

class PlaylistRepository implements IPlaylistRepository {
  final PlaylistsService _api;
  final OfflineStorage _storage;

  PlaylistRepository({PlaylistsService? api, OfflineStorage? storage})
      : _api = api ?? PlaylistsService(),
        _storage = storage ?? OfflineStorage();

  @override
  Future<List<Playlist>> getPlaylists({
    required DataSource source,
    int limit = 20,
    int offset = 0,
    bool forceRefresh = false,
  }) async {
    if (source == DataSource.remote) {
      final result = await _api.getPlaylists(limit: limit, offset: offset);
      final playlists = result['data'].map<Playlist>((json) => Playlist(
        id: json['id'],
        name: json['name'],
        description: json['description'],
        isPublic: json['is_public'],
        userId: 0,
        ownerName: json['owner_name'],
        updatedAt: json['updated_at'] is String
            ? DateTime.tryParse(json['updated_at'] as String)
            : null,
        )).toList();
      for (final p in playlists) {
        await _storage.insertPlaylist(p);
      }
      return playlists;
    } else {
      return await _storage.getAllPlaylists();
    }
  }

  @override
  Future<Playlist> createPlaylist(String name, {String? description, bool isPublic = false, DataSource source = DataSource.remote}) async {
    if (source == DataSource.local) {
      return _storage.createPlaylistLocal(name,
          description: description, isPublic: isPublic);
    }
    final playlist = await _api.createPlaylist(name, description: description, isPublic: isPublic);
    await _storage.insertPlaylist(playlist);
    return playlist;
  }

  @override
  Future<void> deletePlaylist(String playlistId, {DataSource source = DataSource.remote}) async {
    if (source == DataSource.local) {
      await _storage.markPlaylistAsDeleted(playlistId);
      return;
    }
    await _api.deletePlaylist(playlistId);
    await _storage.permanentlyDeletePlaylist(playlistId);
  }

  @override
  Future<Playlist> updatePlaylist(String playlistId, {String? name, String? description, bool? isPublic, DataSource source = DataSource.remote}) async {
    if (source == DataSource.local) {
      await _storage.updatePlaylistLocal(playlistId,
          name: name, description: description, isPublic: isPublic);
      final row = await _storage.getPlaylistRow(playlistId);
      return Playlist(
        id: playlistId,
        name: row?['name'] as String? ?? name ?? '',
        description: row?['description'] as String?,
        isPublic: (row?['is_public'] as int? ?? 0) == 1,
        userId: 0,
      );
    }
    final updated = await _api.updatePlaylist(playlistId,
        name: name, description: description, isPublic: isPublic);
    await _storage.insertPlaylist(updated);
    return updated;
  }

  @override
  Future<Map<String, dynamic>> getPlaylistDetail(String playlistId, {required DataSource source}) async {
    if (source == DataSource.remote) {
      final detail = await _api.getPlaylistDetail(playlistId);
      await _storage.savePlaylistTracks(playlistId, detail['tracks']);
      return detail;
    } else {
      final tracks = await _storage.getPlaylistTracks(playlistId);
      final playlist = (await _storage.getAllPlaylists()).firstWhere((p) => p.id == playlistId);
      return {'playlist': playlist, 'tracks': tracks};
    }
  }

  @override
  Future<void> addTrackToPlaylist(String playlistId, String trackMbid, {DataSource source = DataSource.remote}) async {
    if (source == DataSource.local) {
      await _storage.ensureTrackMetadata(
          Track(id: trackMbid, title: '', artist: ''));
      final current =
          (await _storage.getPlaylistTracks(playlistId)).map((t) => t.id).toList();
      if (!current.contains(trackMbid)) {
        await _storage.updatePlaylistLocal(playlistId,
            trackIds: [...current, trackMbid]);
      }
      return;
    }
    await _api.addTrackToPlaylist(playlistId, trackMbid);
  }

  @override
  Future<void> removeTrackFromPlaylist(String playlistId, String trackMbid, {DataSource source = DataSource.remote}) async {
    if (source == DataSource.local) {
      final current =
          (await _storage.getPlaylistTracks(playlistId)).map((t) => t.id).toList();
      if (current.contains(trackMbid)) {
        current.remove(trackMbid);
        await _storage.updatePlaylistLocal(playlistId, trackIds: current);
      }
      return;
    }
    await _api.removeTrackFromPlaylist(playlistId, trackMbid);
  }
}
