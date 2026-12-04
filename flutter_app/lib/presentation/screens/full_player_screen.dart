import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/responsive/device_adaptation.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/track_entity.dart';

class FullPlayerScreen extends StatefulWidget {
  final ValueListenable<TrackEntity?> trackListenable;
  final ValueListenable<bool> isPlayingListenable;
  final ValueListenable<int> currentTimeListenable;
  final ValueListenable<int> durationListenable;
  final ValueListenable<bool> isShuffleListenable;
  final ValueListenable<String> repeatModeListenable;
  final ValueListenable<Set<String>> likedTrackIdsListenable;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final ValueChanged<int> onSeek;
  final VoidCallback onToggleShuffle;
  final VoidCallback onToggleRepeat;
  final VoidCallback onToggleLike;

  const FullPlayerScreen({
    super.key,
    required this.trackListenable,
    required this.isPlayingListenable,
    required this.currentTimeListenable,
    required this.durationListenable,
    required this.isShuffleListenable,
    required this.repeatModeListenable,
    required this.likedTrackIdsListenable,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrevious,
    required this.onSeek,
    required this.onToggleShuffle,
    required this.onToggleRepeat,
    required this.onToggleLike,
  });

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  double? _dragSeekSeconds;
  double _dragDismissY = 0.0;
  double _coverSwipeDx = 0.0;

  String _formatDuration(int sec) {
    final safe = sec < 0 ? 0 : sec;
    final m = (safe ~/ 60).toString();
    final s = (safe % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final adapt = DeviceAdaptation.of(context);
    final viewportHeight = MediaQuery.of(context).size.height;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: (details) {
        if (details.delta.dy > 0 || _dragDismissY > 0) {
          setState(() {
            _dragDismissY = (_dragDismissY + details.delta.dy).clamp(0.0, 260.0);
          });
        }
      },
      onVerticalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (_dragDismissY > adapt.playerDismissDistance(viewportHeight) ||
            v > adapt.playerDismissVelocity) {
          Navigator.of(context).pop();
        } else if (_dragDismissY > 0) {
          setState(() => _dragDismissY = 0.0);
        }
      },
      onVerticalDragCancel: () {
        if (_dragDismissY > 0) {
          setState(() => _dragDismissY = 0.0);
        }
      },
      child: AnimatedContainer(
        duration: _dragDismissY == 0
            ? const Duration(milliseconds: 160)
            : Duration.zero,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0.0, _dragDismissY, 0.0),
        child: Scaffold(
          backgroundColor: colors.background,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final artSize = math
                    .min(constraints.maxWidth * 0.56, constraints.maxHeight * 0.34)
                    .clamp(112.0, 260.0);
                final playBtnSize = adapt.dp(68).clamp(58.0, 78.0);

                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: adapt.dp(24).clamp(16.0, 32.0),
                        vertical: adapt.dp(16).clamp(10.0, 22.0),
                      ),
                      child: ValueListenableBuilder<TrackEntity?>(
                        valueListenable: widget.trackListenable,
                        builder: (context, track, _) {
                          return ValueListenableBuilder<bool>(
                            valueListenable: widget.isPlayingListenable,
                            builder: (context, isPlaying, _) {
                              return Column(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  // Top Bar (Minimize & Like)
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      IconButton(
                                        onPressed: () => Navigator.of(context).pop(),
                                        icon: Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          color: colors.textPrimary,
                                          size: 32,
                                        ),
                                      ),
                                      ValueListenableBuilder<Set<String>>(
                                        valueListenable: widget.likedTrackIdsListenable,
                                        builder: (context, likedIds, _) {
                                          final isLiked =
                                              track != null && likedIds.contains(track.id);
                                          return IconButton(
                                            onPressed: widget.onToggleLike,
                                            icon: Icon(
                                              isLiked
                                                  ? Icons.favorite_rounded
                                                  : Icons.favorite_border_rounded,
                                              color: isLiked
                                                  ? AppTheme.primaryPurple
                                                  : colors.textMuted,
                                              size: 26,
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 16),

                                  // Swipeable Cover Art Zone (1:1 finger follow; Left = Next, Right = Previous)
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onHorizontalDragUpdate: (details) {
                                        setState(() {
                                          _coverSwipeDx = (_coverSwipeDx + details.delta.dx)
                                              .clamp(-130.0, 130.0);
                                        });
                                      },
                                      onHorizontalDragEnd: (details) {
                                        final v = details.primaryVelocity ?? 0;
                                        final dx = _coverSwipeDx;
                                        final coverThreshold =
                                            adapt.coverSwipeDistance(constraints.maxWidth);
                                        final coverVel = adapt.coverSwipeVelocity;
                                        final minFlickDx = adapt.subPageFlickDistance;
                                        setState(() => _coverSwipeDx = 0.0);
                                        if (dx < -coverThreshold ||
                                            (v < -coverVel && dx < -minFlickDx)) {
                                          widget.onNext();
                                        } else if (dx > coverThreshold ||
                                            (v > coverVel && dx > minFlickDx)) {
                                          widget.onPrevious();
                                        }
                                      },
                                      onHorizontalDragCancel: () {
                                        if (_coverSwipeDx != 0.0) {
                                          setState(() => _coverSwipeDx = 0.0);
                                        }
                                      },
                                      child: AnimatedContainer(
                                        duration: _coverSwipeDx == 0.0
                                            ? const Duration(milliseconds: 170)
                                            : Duration.zero,
                                        curve: Curves.easeOutCubic,
                                        transform: Matrix4.translationValues(_coverSwipeDx, 0.0, 0.0),
                                        child: RepaintBoundary(
                                          child: Container(
                                            width: artSize,
                                            height: artSize,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: colors.surface,
                                              border: Border.all(
                                                color: AppTheme.primaryPurple
                                                    .withOpacity(isPlaying ? 0.8 : 0.3),
                                                width: 2.5,
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: AppTheme.primaryPurple
                                                      .withOpacity(isPlaying ? 0.22 : 0.06),
                                                  blurRadius: 18,
                                                  spreadRadius: 2,
                                                ),
                                              ],
                                            ),
                                            child: Center(
                                              child: Icon(
                                                Icons.music_note_rounded,
                                                size: artSize * 0.36,
                                                color: isPlaying ? colors.accent : colors.textMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 20),

                                  // Clean Track Title Only
                                  Text(
                                    track?.title ?? '',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: adapt.dp(22).clamp(18.0, 26.0),
                                      fontWeight: FontWeight.w900,
                                      color: colors.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),

                                  const SizedBox(height: 20),

                                  // Real-time Scrubber Slider isolated via ValueListenableBuilder
                                  RepaintBoundary(
                                    child: ValueListenableBuilder<int>(
                                      valueListenable: widget.currentTimeListenable,
                                      builder: (context, currentTime, _) {
                                        return ValueListenableBuilder<int>(
                                          valueListenable: widget.durationListenable,
                                          builder: (context, duration, _) {
                                            final safeDuration = duration > 0 ? duration : 1;
                                            final displayPos = (_dragSeekSeconds ?? currentTime.toDouble())
                                                .clamp(0.0, safeDuration.toDouble());
                                            final displaySeconds = displayPos.round();
                                            return Column(
                                              children: [
                                                SliderTheme(
                                                  data: SliderTheme.of(context).copyWith(
                                                    trackHeight: 6,
                                                    activeTrackColor: const Color(0xFFC084FC),
                                                    inactiveTrackColor: colors.sliderInactive,
                                                    thumbColor: AppTheme.primaryPurple,
                                                    thumbShape: const RoundSliderThumbShape(
                                                      enabledThumbRadius: 7,
                                                    ),
                                                  ),
                                                  child: Slider(
                                                    value: displayPos,
                                                    min: 0,
                                                    max: safeDuration.toDouble(),
                                                    onChangeStart: (val) {
                                                      setState(() => _dragSeekSeconds = val);
                                                    },
                                                    onChanged: (val) {
                                                      setState(() => _dragSeekSeconds = val);
                                                    },
                                                    onChangeEnd: (val) {
                                                      setState(() => _dragSeekSeconds = null);
                                                      widget.onSeek(val.round());
                                                    },
                                                  ),
                                                ),
                                                Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                                  child: Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment.spaceBetween,
                                                    children: [
                                                      Text(
                                                        _formatDuration(displaySeconds),
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          color: colors.textMuted,
                                                          fontFamily: 'monospace',
                                                        ),
                                                      ),
                                                      Text(
                                                        '-${_formatDuration(safeDuration - displaySeconds)}',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          color: colors.textMuted,
                                                          fontFamily: 'monospace',
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            );
                                          },
                                        );
                                      },
                                    ),
                                  ),

                                  const SizedBox(height: 20),

                                  // Transport Controls
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                    children: [
                                      ValueListenableBuilder<bool>(
                                        valueListenable: widget.isShuffleListenable,
                                        builder: (context, isShuffle, _) {
                                          return IconButton(
                                            onPressed: widget.onToggleShuffle,
                                            icon: Icon(
                                              Icons.shuffle_rounded,
                                              color:
                                                  isShuffle ? colors.accent : colors.textMuted,
                                              size: 22,
                                            ),
                                          );
                                        },
                                      ),
                                      IconButton(
                                        onPressed: widget.onPrevious,
                                        icon: Icon(
                                          Icons.skip_previous_rounded,
                                          color: colors.textPrimary,
                                          size: 36,
                                        ),
                                      ),
                                      GestureDetector(
                                        onTap: widget.onPlayPause,
                                        child: Container(
                                          width: playBtnSize,
                                          height: playBtnSize,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: const LinearGradient(
                                              colors: [
                                                AppTheme.primaryPurple,
                                                AppTheme.deepPurple,
                                              ],
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: AppTheme.primaryPurple.withOpacity(0.35),
                                                blurRadius: 12,
                                              ),
                                            ],
                                          ),
                                          child: Icon(
                                            isPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            color: Colors.white,
                                            size: (playBtnSize * 0.56).clamp(32.0, 44.0),
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        onPressed: widget.onNext,
                                        icon: Icon(
                                          Icons.skip_next_rounded,
                                          color: colors.textPrimary,
                                          size: 36,
                                        ),
                                      ),
                                      ValueListenableBuilder<String>(
                                        valueListenable: widget.repeatModeListenable,
                                        builder: (context, repeatMode, _) {
                                          return IconButton(
                                            onPressed: widget.onToggleRepeat,
                                            icon: Icon(
                                              repeatMode == 'one'
                                                  ? Icons.repeat_one_rounded
                                                  : Icons.repeat_rounded,
                                              color: repeatMode != 'off'
                                                  ? colors.accent
                                                  : colors.textMuted,
                                              size: 22,
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 16),
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
