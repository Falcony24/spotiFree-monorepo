import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:spotifree/l10n/app_localizations.dart';
import 'package:spotifree/providers/player_provider.dart';
import 'package:spotifree/utils/app_theme.dart';
import 'package:spotifree/widgets/player_bar.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: Consumer<PlayerProvider>(
        builder: (context, player, child) {
          final track = player.currentTrack;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [

                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.keyboard_arrow_down, size: 30),
                        color: AppTheme.textPrimary,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const Spacer(),
                    ],
                  ),
                  const Spacer(),

                  Center(
                    child: SizedBox(
                      width: MediaQuery.of(context).size.width * 0.8,
                      height: MediaQuery.of(context).size.width * 0.8,
                      child: const CoverPlaceholder(size: double.infinity),
                    ),
                  ),
                  const Spacer(),

                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track?.title ?? t.noPlayingTrack,
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              track?.artist ?? '',
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 15,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      if (track != null)
                        TrackLikeButton(track: track, iconSize: 28),
                    ],
                  ),
                  const SizedBox(height: 12),

                  _SeekBar(
                    position: player.position,
                    duration: player.duration,
                    dragValue: _dragValue,
                    onChangeStart: (v) => setState(() => _dragValue = v),
                    onChanged: (v) => setState(() => _dragValue = v),
                    onChangeEnd: (v) {
                      setState(() => _dragValue = null);
                      final duration = player.duration;
                      player.seekTo(
                        Duration(
                          milliseconds: (v * duration.inMilliseconds).round(),
                        ),
                      );
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          formatDuration(
                            _dragValue != null
                                ? Duration(
                                    milliseconds:
                                        (_dragValue! *
                                                player.duration.inMilliseconds)
                                            .round(),
                                  )
                                : player.position,
                          ),
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          formatDuration(player.duration),
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        iconSize: 26,
                        icon: const Icon(Icons.shuffle),
                        color: player.isShuffled
                            ? AppTheme.accent
                            : AppTheme.textSecondary,
                        onPressed: player.toggleShuffle,
                      ),
                      IconButton(
                        iconSize: 36,
                        icon: const Icon(Icons.skip_previous),
                        color: player.hasPrevious
                            ? AppTheme.textPrimary
                            : AppTheme.textMuted,
                        onPressed: player.hasPrevious ? player.previous : null,
                      ),
                      Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(
                          color: AppTheme.textPrimary,
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          iconSize: 36,
                          icon: Icon(
                            player.isPlaying ? Icons.pause : Icons.play_arrow,
                          ),
                          color: Colors.black,
                          onPressed: () => player.isPlaying
                              ? player.pause()
                              : player.resume(),
                        ),
                      ),
                      IconButton(
                        iconSize: 36,
                        icon: const Icon(Icons.skip_next),
                        color: player.hasNext
                            ? AppTheme.textPrimary
                            : AppTheme.textMuted,
                        onPressed: player.hasNext ? player.next : null,
                      ),
                      IconButton(
                        iconSize: 26,
                        icon: Icon(switch (player.repeatMode) {
                          PlayerRepeatMode.one => Icons.repeat_one,
                          _ => Icons.repeat,
                        }),
                        color: player.repeatMode != PlayerRepeatMode.off
                            ? AppTheme.accent
                            : AppTheme.textSecondary,
                        onPressed: player.cycleRepeatMode,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  Row(
                    children: [
                      const Icon(
                        Icons.volume_down,
                        color: AppTheme.textSecondary,
                        size: 22,
                      ),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: AppTheme.textPrimary,
                            inactiveTrackColor: AppTheme.surfaceHover,
                            thumbColor: AppTheme.textPrimary,
                            overlayShape: SliderComponentShape.noOverlay,
                            trackHeight: 3,
                          ),
                          child: Slider(
                            value: player.volume,
                            onChanged: player.setVolume,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.volume_up,
                        color: AppTheme.textSecondary,
                        size: 22,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SeekBar extends StatelessWidget {
  final Duration position;
  final Duration duration;
  final double? dragValue;
  final ValueChanged<double> onChangeStart;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  const _SeekBar({
    required this.position,
    required this.duration,
    required this.dragValue,
    required this.onChangeStart,
    required this.onChanged,
    required this.onChangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    final max = duration.inMilliseconds;
    final value =
        dragValue ??
        (max > 0 ? (position.inMilliseconds / max).clamp(0.0, 1.0) : 0.0);
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: AppTheme.accent,
        inactiveTrackColor: AppTheme.surfaceHover,
        thumbColor: AppTheme.textPrimary,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        trackHeight: 3,
      ),
      child: Slider(
        value: value,
        onChanged: max > 0 ? onChanged : null,
        onChangeStart: max > 0 ? onChangeStart : null,
        onChangeEnd: max > 0 ? onChangeEnd : null,
      ),
    );
  }
}
