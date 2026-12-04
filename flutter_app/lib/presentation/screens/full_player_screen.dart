import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/responsive/device_adaptation.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/track_entity.dart';
import '../widgets/water_droplet_route.dart';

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
  double _dragDismissDy = 0.0;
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
    final dismissSpan = math.max(260.0, viewportHeight * 0.56);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: (_) {
        _dragDismissDy = 0.0;
        WaterDropletRevealRoute.maybeOf(context)?.startInteractiveDismiss();
      },
      onVerticalDragUpdate: (details) {
        _dragDismissDy = math.max(0.0, _dragDismissDy + details.delta.dy);
        final progress = (1.0 - (_dragDismissDy / dismissSpan)).clamp(0.02, 1.0);
        WaterDropletRevealRoute.maybeOf(context)?.updateInteractiveDismiss(progress);
      },
      onVerticalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0.0;
        final route = WaterDropletRevealRoute.maybeOf(context);
        if (route != null) {
          route.endInteractiveDismiss(
            velocityPixelsPerSec: v,
            dismissVelocityThreshold: math.max(320.0, adapt.playerDismissVelocity * 2.0),
          );
        } else if (_dragDismissDy > adapt.playerDismissDistance(viewportHeight) ||
            v > adapt.playerDismissVelocity) {
          Navigator.of(context).pop();
        }
        _dragDismissDy = 0.0;
      },
      onVerticalDragCancel: () {
        _dragDismissDy = 0.0;
        WaterDropletRevealRoute.maybeOf(context)?.cancelInteractiveDismiss();
      },
      child: Scaffold(
        backgroundColor: colors.background,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder<bool>(
                  valueListenable: widget.isPlayingListenable,
                  builder: (context, isPlaying, _) {
                    return _LiquidInkBackdrop(
                      isDark: colors.isDark,
                      isPlaying: isPlaying,
                    );
                  },
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
              final artSize = math
                  .min(constraints.maxWidth * 0.56, constraints.maxHeight * 0.34)
                  .clamp(112.0, 260.0);
              final playBtnSize = adapt.dp(68).clamp(58.0, 78.0);
              final needsScroll = constraints.maxHeight < 430.0;

              return SingleChildScrollView(
                physics: needsScroll
                    ? const ClampingScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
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
          ],
        ),
      ),
    );
  }
}

class _LiquidInkBackdrop extends StatefulWidget {
  final bool isDark;
  final bool isPlaying;

  const _LiquidInkBackdrop({
    required this.isDark,
    required this.isPlaying,
  });

  @override
  State<_LiquidInkBackdrop> createState() => _LiquidInkBackdropState();
}

class _LiquidInkBackdropState extends State<_LiquidInkBackdrop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _ctrl;
  Animation<double>? _routeAnim;
  bool _isAppResumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 14000),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final routeAnim = ModalRoute.of(context)?.animation;
    if (routeAnim != _routeAnim) {
      _routeAnim?.removeStatusListener(_onRouteStatus);
      _routeAnim = routeAnim;
      _routeAnim?.addStatusListener(_onRouteStatus);
    }
    _syncAnimationState();
  }

  @override
  void didUpdateWidget(covariant _LiquidInkBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      _syncAnimationState();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_isAppResumed != resumed) {
      _isAppResumed = resumed;
      _syncAnimationState();
    }
  }

  void _onRouteStatus(AnimationStatus _) {
    if (mounted) _syncAnimationState();
  }

  void _syncAnimationState() {
    final routeReady = _routeAnim == null || _routeAnim!.isCompleted;
    final shouldRun = widget.isPlaying && _isAppResumed && routeReady;
    if (shouldRun && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!shouldRun && _ctrl.isAnimating) {
      _ctrl.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _routeAnim?.removeStatusListener(_onRouteStatus);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final w = size.width;
    final h = size.height;
    final plumeSize = math.max(w, h) * 0.56;

    // Pre-rasterized static GPU textures: painted ONCE, never re-painted on animation frames
    final primaryPlume = RepaintBoundary(
      child: SizedBox(
        width: plumeSize,
        height: plumeSize,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              colors: widget.isDark
                  ? [
                      AppTheme.primaryPurple.withOpacity(0.58),
                      AppTheme.deepPurple.withOpacity(0.32),
                      const Color(0xFF6D28D9).withOpacity(0.10),
                      const Color(0x0007050B),
                    ]
                  : [
                      AppTheme.primaryPurple.withOpacity(0.30),
                      const Color(0xFFC084FC).withOpacity(0.20),
                      const Color(0xFFE9D5FF).withOpacity(0.08),
                      const Color(0x00FFFFFF),
                    ],
              stops: const [0.0, 0.35, 0.68, 1.0],
            ),
          ),
        ),
      ),
    );

    final secondaryPlume = RepaintBoundary(
      child: SizedBox(
        width: plumeSize,
        height: plumeSize,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              colors: widget.isDark
                  ? [
                      const Color(0xFFC084FC).withOpacity(0.40),
                      AppTheme.accentIndigo.withOpacity(0.28),
                      AppTheme.deepPurple.withOpacity(0.08),
                      const Color(0x0007050B),
                    ]
                  : [
                      AppTheme.deepPurple.withOpacity(0.22),
                      const Color(0xFFD8B4FE).withOpacity(0.16),
                      const Color(0xFFF3E8FF).withOpacity(0.06),
                      const Color(0x00FFFFFF),
                    ],
              stops: const [0.0, 0.36, 0.68, 1.0],
            ),
          ),
        ),
      ),
    );

    return RepaintBoundary(
      child: Opacity(
        opacity: widget.isPlaying ? 1.0 : 0.72,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Static subtle base wash (0% CPU/GPU animation cost)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: widget.isDark
                      ? [
                          AppTheme.deepPurple.withOpacity(0.24),
                          const Color(0x0007050B),
                          AppTheme.accentIndigo.withOpacity(0.18),
                        ]
                      : [
                          const Color(0xFFF3E8FF).withOpacity(0.68),
                          const Color(0x00FFFFFF),
                          const Color(0xFFEDE9FE).withOpacity(0.55),
                        ],
                ),
              ),
            ),

            // Compositor-only stretched liquid ink plume 1 (zero shader redraws per frame)
            AnimatedBuilder(
              animation: _ctrl,
              child: primaryPlume,
              builder: (context, child) {
                final t = _ctrl.value * math.pi * 2.0;
                final dx = -w * 0.12 + w * 0.24 * math.sin(t);
                final dy = -h * 0.16 + h * 0.18 * math.cos(t * 0.9);
                final angle = -0.45 + 0.32 * math.sin(t);
                return Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..translate(dx, dy)
                    ..rotateZ(angle)
                    ..scale(2.35, 0.48),
                  child: child,
                );
              },
            ),

            // Compositor-only stretched liquid ink plume 2 (counter-flowing)
            AnimatedBuilder(
              animation: _ctrl,
              child: secondaryPlume,
              builder: (context, child) {
                final t = _ctrl.value * math.pi * 2.0;
                final dx = w * 0.14 + w * 0.22 * math.cos(t + 1.4);
                final dy = h * 0.18 + h * 0.16 * math.sin(t + 0.7);
                final angle = 0.52 - 0.30 * math.cos(t + 0.4);
                return Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..translate(dx, dy)
                    ..rotateZ(angle)
                    ..scale(2.45, 0.44),
                  child: child,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
