import 'package:spotifree/domain/repositories/i_playlist_repository.dart';
import 'package:spotifree/models/playlist.dart';
import 'package:spotifree/providers/mode_provider.dart';
import 'package:spotifree/utils/constants.dart';

class ManagePlaylistUseCase {
  final IPlaylistRepository repository;
  final ModeProvider modeProvider;

  ManagePlaylistUseCase({required this.repository, required this.modeProvider});

  DataSource get _source =>
      modeProvider.isOfflineMode ? DataSource.local : DataSource.remote;

  Future<Playlist> createPlaylist(String name, {String? description, bool isPublic = false}) async {
    return await repository.createPlaylist(name, description: description, isPublic: isPublic, source: _source);
  }

  Future<void> deletePlaylist(String playlistId) async {
    await repository.deletePlaylist(playlistId, source: _source);
  }

  Future<Playlist> updatePlaylist(String playlistId, {String? name, String? description, bool? isPublic}) async {
    return await repository.updatePlaylist(playlistId, name: name, description: description, isPublic: isPublic, source: _source);
  }

  Future<void> addTrackToPlaylist(String playlistId, String trackMbid) async {
    await repository.addTrackToPlaylist(playlistId, trackMbid, source: _source);
  }

  Future<void> removeTrackFromPlaylist(String playlistId, String trackMbid) async {
    await repository.removeTrackFromPlaylist(playlistId, trackMbid, source: _source);
  }
}
