import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:spotifree/models/track.dart';
import 'package:spotifree/providers/liked_provider.dart';
import 'package:spotifree/providers/player_provider.dart';
import 'package:spotifree/screens/now_playing_screen.dart';
import 'package:spotifree/utils/app_theme.dart';

String formatDuration(Duration d) {
  final minutes = d.inMinutes;
  final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  static void openNowPlaying(BuildContext context) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (_, animation, _) => const NowPlayingScreen(),
        transitionsBuilder: (_, animation, _, child) {
          final offsetAnimation =
              Tween<Offset>(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              );
          return SlideTransition(position: offsetAnimation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerProvider>(
      builder: (context, player, child) {
        final track = player.currentTrack;
        if (track == null) return const SizedBox.shrink();

        return Container(
          decoration: const BoxDecoration(
            color: AppTheme.surface,
            border: Border(top: BorderSide(color: AppTheme.border, width: 0.5)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => openNowPlaying(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      const CoverPlaceholder(size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.title,
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              track.artist,
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      TrackLikeButton(track: track, iconSize: 22),
                      IconButton(
                        iconSize: 30,
                        color: AppTheme.textPrimary,
                        icon: Icon(
                          player.isPlaying ? Icons.pause : Icons.play_arrow,
                        ),
                        onPressed: () =>
                            player.isPlaying ? player.pause() : player.resume(),
                      ),
                      IconButton(
                        icon: const Icon(Icons.skip_next),
                        color: player.hasNext
                            ? AppTheme.textPrimary
                            : AppTheme.textMuted,
                        onPressed: player.hasNext ? player.next : null,
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: 2,
                child: LinearProgressIndicator(
                  value: player.progress,
                  backgroundColor: AppTheme.surfaceLight,
                  valueColor: const AlwaysStoppedAnimation(AppTheme.accent),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class CoverPlaceholder extends StatelessWidget {
  final double size;
  const CoverPlaceholder({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: size,
        height: size,
        color: AppTheme.surfaceLight,
        child: Icon(
          Icons.music_note,
          color: AppTheme.textMuted,
          size: size * 0.5,
        ),
      ),
    );
  }
}

class TrackLikeButton extends StatelessWidget {
  final Track track;
  final double iconSize;
  const TrackLikeButton({super.key, required this.track, this.iconSize = 22});

  @override
  Widget build(BuildContext context) {
    final likedProvider = context.watch<LikedProvider<Track>>();
    final isLiked = likedProvider.isLiked(track.id);
    return IconButton(
      iconSize: iconSize,
      icon: Icon(isLiked ? Icons.favorite : Icons.favorite_border),
      color: isLiked ? AppTheme.accent : AppTheme.textSecondary,
      onPressed: () => likedProvider.toggleLike(track),
    );
  }
}
