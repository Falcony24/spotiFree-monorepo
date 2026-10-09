import 'package:spotifree/models/album.dart';
import 'package:spotifree/models/artist.dart';
import 'package:spotifree/models/track.dart';
import 'package:spotifree/models/playlist.dart';

Map<String, dynamic> albumJson({
  String id = 'mbid-album-1',
  String title = 'Test Album',
  String? artist = 'Test Artist',
  String? coverUrl = 'http://example.com/cover.jpg',
}) =>
    {
      'id': id,
      'title': title,
      'artist': artist,
      'cover_url': coverUrl,
    };

Album album({
  String id = 'mbid-album-1',
  String title = 'Test Album',
  String? artist = 'Test Artist',
}) =>
    Album(id: id, title: title, artist: artist);

Map<String, dynamic> artistJson({
  String id = 'mbid-artist-1',
  String name = 'Test Artist',
  String? sortName = 'Artist, Test',
}) =>
    {
      'id': id,
      'name': name,
      'sort_name': sortName,
    };

Artist artist({
  String id = 'mbid-artist-1',
  String name = 'Test Artist',
}) =>
    Artist(id: id, name: name);

Map<String, dynamic> trackJson({
  String id = 'mbid-track-1',
  String title = 'Test Track',
  String artist = 'Test Artist',
  int? duration = 180000,
}) =>
    {
      'id': id,
      'title': title,
      'artist': artist,
      'duration': duration,
    };

Track track({
  String id = 'mbid-track-1',
  String title = 'Test Track',
  String artist = 'Test Artist',
}) =>
    Track(id: id, title: title, artist: artist);

Map<String, dynamic> playlistJson({
  String id = 'guid-playlist-1',
  String name = 'Test Playlist',
  String? description,
  bool isPublic = false,
  int userId = 1,
}) =>
    {
      'id': id,
      'name': name,
      'description': description,
      'is_public': isPublic,
      'user_id': userId,
      'owner_name': 'owner',
    };

Playlist playlist({
  String id = 'guid-playlist-1',
  String name = 'Test Playlist',
  bool isPublic = false,
  int userId = 1,
  DateTime? updatedAt,
}) =>
    Playlist(
        id: id, name: name, isPublic: isPublic, userId: userId, updatedAt: updatedAt);