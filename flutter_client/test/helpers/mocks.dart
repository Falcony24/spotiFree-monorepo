import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mockito/annotations.dart';

import 'package:spotifree/data/services/authenticated_http_client.dart';
import 'package:spotifree/data/services/auth_service.dart';
import 'package:spotifree/data/services/albums_service.dart';
import 'package:spotifree/data/services/artists_service.dart';
import 'package:spotifree/data/services/tracks_service.dart';
import 'package:spotifree/data/services/playlists_service.dart';
import 'package:spotifree/data/services/favorites_service.dart';
import 'package:spotifree/data/services/search_service.dart';
import 'package:spotifree/data/services/offline_storage.dart';
import 'package:spotifree/data/repositories/track_repository.dart';

import 'package:spotifree/domain/repositories/i_album_repository.dart';
import 'package:spotifree/domain/repositories/i_artist_repository.dart';
import 'package:spotifree/domain/repositories/i_track_repository.dart';
import 'package:spotifree/domain/repositories/i_playlist_repository.dart';
import 'package:spotifree/domain/repositories/i_favorites_repository.dart';

import 'package:spotifree/providers/mode_provider.dart';

@GenerateMocks([
  http.Client,
  FlutterSecureStorage,
  AuthenticatedHttpClient,
  AuthService,
  AlbumsService,
  ArtistsService,
  TracksService,
  PlaylistsService,
  FavoritesService,
  SearchService,
  OfflineStorage,
  TrackRepository,
  IAlbumRepository,
  IArtistRepository,
  ITrackRepository,
  IPlaylistRepository,
  IFavoritesRepository,
  ModeProvider,
])
void main() {}