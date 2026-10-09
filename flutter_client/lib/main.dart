import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:spotifree/data/repositories/track_repository.dart';
import 'package:spotifree/data/services/search_service.dart';

import 'package:spotifree/domain/factories/get_liked_use_case_factory.dart';
import 'package:spotifree/domain/factories/toggle_like_use_case_factory.dart';
import 'package:spotifree/domain/usecases/delete_downloaded_track_use_case.dart';
import 'package:spotifree/domain/usecases/download_track_use_case.dart';
import 'package:spotifree/domain/usecases/search_use_case.dart';
import 'package:spotifree/l10n/app_localizations.dart';
import 'package:spotifree/providers/audio_service_provider.dart';
import 'package:spotifree/providers/search_provider.dart';
import 'package:provider/provider.dart';
import 'package:internet_connection_checker/internet_connection_checker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:spotifree/providers/auth_provider.dart';
import 'package:spotifree/providers/mode_provider.dart';
import 'package:spotifree/providers/playlist_provider.dart';
import 'package:spotifree/providers/playlist_tracks_provider.dart';
import 'package:spotifree/providers/downloaded_tracks_provider.dart';
import 'package:spotifree/providers/player_provider.dart';
import 'package:spotifree/providers/albums_provider.dart';
import 'package:spotifree/providers/artist_details_provider.dart';
import 'package:spotifree/providers/artist_albums_provider.dart';
import 'package:spotifree/providers/artist_tracks_provider.dart';
import 'package:spotifree/providers/liked_provider.dart';

import 'package:spotifree/domain/usecases/get_playlists_use_case.dart';
import 'package:spotifree/domain/usecases/manage_playlist_use_case.dart';
import 'package:spotifree/domain/usecases/get_playlist_tracks_use_case.dart';
import 'package:spotifree/domain/usecases/get_albums_use_case.dart';
// import 'package:spotifree/domain/usecases/get_album_tracks_use_case.dart';
import 'package:spotifree/domain/usecases/get_artist_use_case.dart';
import 'package:spotifree/domain/usecases/get_artist_albums_use_case.dart';
import 'package:spotifree/domain/usecases/get_artist_tracks_use_case.dart';

import 'package:spotifree/data/repositories/favorites_repository.dart';
import 'package:spotifree/data/repositories/playlist_repository.dart';
import 'package:spotifree/data/repositories/album_repository.dart';
import 'package:spotifree/data/repositories/artist_repository.dart';

import 'package:spotifree/models/track.dart';
import 'package:spotifree/models/album.dart';
import 'package:spotifree/models/artist.dart';

import 'package:spotifree/screens/login_screen.dart';
import 'package:spotifree/screens/register_screen.dart';
import 'package:spotifree/widgets/authenticated_wrapper.dart';

import 'package:spotifree/data/services/sync_service.dart';
import 'package:spotifree/utils/app_theme.dart';

final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

StreamSubscription? _syncSubscription;
final SyncService _sharedSyncService = SyncService();
bool _startupSyncTriggered = false;

Future<void> _triggerStartupSync() async {
  if (_startupSyncTriggered) return;
  _startupSyncTriggered = true;
  try {
    if (await InternetConnectionChecker().hasConnection) {
      await _sharedSyncService.syncAll();
    }
  } catch (e) {
    debugPrint('Startup sync failed: $e');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Desktop
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final playerProvider = PlayerProvider();
  final modeProvider = ModeProvider();

  _sharedSyncService.isOfflineMode = () => modeProvider.isOfflineMode;

  // Mobile
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    await AudioService.init(
      builder: () => AudioServiceProvider(playerProvider: playerProvider),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.example.spotifree.audio',
        androidNotificationChannelName: 'SpotiFree Audio',
        androidNotificationOngoing: true,
      ),
    );
  }

  runApp(MyApp(playerProvider: playerProvider, modeProvider: modeProvider));
  _startSyncListener();
}

class MyApp extends StatelessWidget {
  final PlayerProvider playerProvider;
  final ModeProvider modeProvider;
  const MyApp({super.key, required this.playerProvider, required this.modeProvider});

  @override
  Widget build(BuildContext context) {
    final favoritesRepository = FavoritesRepository();
    final playlistRepository = PlaylistRepository();
    final albumRepository = AlbumRepository();
    final artistRepository = ArtistRepository();
    final trackRepository = TrackRepository();
    
    final getLikedTracksUseCase = GetLikedUseCaseFactory.create<Track>(
      repository: favoritesRepository,
      modeProvider: modeProvider,
    );
    final toggleLikeTrackUseCase = ToggleLikeUseCaseFactory.create<Track>(
        repository: favoritesRepository,
        modeProvider: modeProvider,
    );

    final getLikedAlbumsUseCase = GetLikedUseCaseFactory.create<Album>(
      repository: favoritesRepository,
      modeProvider: modeProvider,
    );
    final toggleLikeAlbumUseCase = ToggleLikeUseCaseFactory.create<Album>(
        repository: favoritesRepository,
        modeProvider: modeProvider,
    );

    final getLikedArtistsUseCase = GetLikedUseCaseFactory.create<Artist>(
      repository: favoritesRepository,
      modeProvider: modeProvider,
    );
    final toggleLikeArtistUseCase = ToggleLikeUseCaseFactory.create<Artist>(
        repository: favoritesRepository,
        modeProvider: modeProvider,
    );

    final getPlaylistsUseCase = GetPlaylistsUseCase(
      repository: playlistRepository,
      modeProvider: modeProvider,
    );
    final managePlaylistUseCase = ManagePlaylistUseCase(
      repository: playlistRepository,
      modeProvider: modeProvider,
    );
    final getPlaylistTracksUseCase = GetPlaylistTracksUseCase(
      repository: playlistRepository,
      modeProvider: modeProvider,
    );

    final getAlbumsUseCase = GetAlbumsUseCase(
      repository: albumRepository,
      modeProvider: modeProvider,
    );
    // final getAlbumTracksUseCase = GetAlbumTracksUseCase(
    //   repository: albumRepository,
    //   modeProvider: modeProvider,
    // );

    final getArtistUseCase = GetArtistUseCase(
      repository: artistRepository,
      modeProvider: modeProvider,
    );
    final getArtistAlbumsUseCase = GetArtistAlbumsUseCase(
      repository: artistRepository,
      modeProvider: modeProvider,
    );
    final getArtistTracksUseCase = GetArtistTracksUseCase(
      repository: artistRepository,
      modeProvider: modeProvider,
    );
    final downloadTrackUseCase = DownloadTrackUseCase(
      repository: trackRepository,
    );
    final deleteDownloadedTrackUseCase = DeleteDownloadedTrackUseCase(
      repository: trackRepository,
    );
    final searchUseCase = SearchUseCase(
      searchService: SearchService()
    );

    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: modeProvider),

        ChangeNotifierProvider(create: (_) => AuthProvider()..loadUser()),

        ChangeNotifierProvider(
          create: (_) => DownloadedTracksProvider(
          downloadUseCase: downloadTrackUseCase, 
          deleteUseCase: deleteDownloadedTrackUseCase
          )
        ),

        ChangeNotifierProvider(
          create: (_) => PlaylistProvider(
            getPlaylistsUseCase: getPlaylistsUseCase,
            managePlaylistUseCase: managePlaylistUseCase,
            modeProvider: modeProvider,
          ),
        ),

        ChangeNotifierProvider(
          create: (_) => PlaylistTracksProvider(
            getPlaylistTracksUseCase: getPlaylistTracksUseCase,
            modeProvider: modeProvider,
          ),
        ),

        ChangeNotifierProvider(
          create: (_) => AlbumsProvider(
            getAlbumsUseCase: getAlbumsUseCase,
            modeProvider: modeProvider,
          ),
        ),

        ChangeNotifierProvider(
          create: (_) => ArtistDetailsProvider(
            getArtistUseCase: getArtistUseCase,
            modeProvider: modeProvider,
          ),
        ),

        ChangeNotifierProvider(
          create: (_) => ArtistAlbumsProvider(
            getArtistAlbumsUseCase: getArtistAlbumsUseCase,
            modeProvider: modeProvider,
          ),
        ),

        ChangeNotifierProvider(
          create: (_) => ArtistTracksProvider(
            getArtistTracksUseCase: getArtistTracksUseCase,
            modeProvider: modeProvider,
          ),
        ),

        ChangeNotifierProvider(
          create: (_) => LikedProvider<Track>(
            getLikedUseCase: getLikedTracksUseCase,
            toggleLikeUseCase: toggleLikeTrackUseCase,
            modeProvider: modeProvider,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => LikedProvider<Album>(
            getLikedUseCase: getLikedAlbumsUseCase,
            toggleLikeUseCase: toggleLikeAlbumUseCase,
            modeProvider: modeProvider,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => LikedProvider<Artist>(
            getLikedUseCase: getLikedArtistsUseCase,
            toggleLikeUseCase: toggleLikeArtistUseCase,
            modeProvider: modeProvider,
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => SearchProvider(
            searchUseCase: searchUseCase,
            modeProvider: modeProvider,
          ),
        ),

        ChangeNotifierProvider.value(value: playerProvider),

        ChangeNotifierProvider<SyncService>.value(value: _sharedSyncService),
      ],
      child: MaterialApp(
        title: 'SpotiFree',
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [
          Locale('pl', 'PL'),
          Locale('en', 'US'),
        ],
        scaffoldMessengerKey: scaffoldMessengerKey,
        theme: AppTheme.darkTheme,
        initialRoute: '/',
        routes: {
          '/': (context) => Consumer<AuthProvider>(
            builder: (context, auth, child) {
              if (auth.isLoading) {
                return const Scaffold(
                  body: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 24),
                        Text(
                          'SpotiFree',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: Colors.white70,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Loading...',
                          style: TextStyle(fontSize: 13, color: Colors.white38),
                        ),
                      ],
                    ),
                  ),
                );
              }
              if (auth.isAuthenticated) {
                _triggerStartupSync();
                return const AuthenticatedWrapper();
              }
              return const LoginScreen();
            },
          ),
          '/register': (context) => const RegisterScreen(),
        },
      ),
    );
  }
}

void _startSyncListener() {
  _syncSubscription = InternetConnectionChecker().onStatusChange.listen((status) async {
    if (status == InternetConnectionStatus.connected) {
      await _sharedSyncService.syncAll();
    }
  });
}