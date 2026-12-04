import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../core/responsive/device_adaptation.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/track_entity.dart';

double _hypot(double x, double y) => math.sqrt(x * x + y * y);

enum _DropletPhase { idle, drag, glide, settle }

class _DropletState {
  final double x;
  final double y;
  final double vx;
  final double vy;
  final double dirX;
  final double dirY;
  final _DropletPhase phase;

  const _DropletState({
    required this.x,
    required this.y,
    this.vx = 0.0,
    this.vy = 0.0,
    this.dirX = 1.0,
    this.dirY = 0.0,
    this.phase = _DropletPhase.idle,
  });
}

class _PortalChord {
  final double tExit;
  final double tEntry;
  final double length;
  final double ux;
  final double uy;

  const _PortalChord({
    required this.tExit,
    required this.tEntry,
    required this.length,
    required this.ux,
    required this.uy,
  });
}

/// Circular water-droplet mini-player orb with 60/120Hz Ticker fling glide,
/// velocity-aligned liquid stretch, glossy specular sheen, and collinear
/// ray-box line-continuation portal wrapping across all screen boundaries.
class MiniPlayerWidget extends StatefulWidget {
  final TrackEntity track;
  final bool isPlaying;
  final ValueListenable<int> currentTimeListenable;
  final ValueListenable<int> durationListenable;
  final double maxWidth;
  final double maxHeight;
  final double topInset;
  final double bottomInset;
  final VoidCallback onPlayPause;
  final ValueChanged<Offset> onTap;

  const MiniPlayerWidget({
    super.key,
    required this.track,
    required this.isPlaying,
    required this.currentTimeListenable,
    required this.durationListenable,
    required this.maxWidth,
    required this.maxHeight,
    required this.topInset,
    required this.bottomInset,
    required this.onPlayPause,
    required this.onTap,
  });

  @override
  State<MiniPlayerWidget> createState() => _MiniPlayerWidgetState();
}

class _MiniPlayerWidgetState extends State<MiniPlayerWidget>
    with TickerProviderStateMixin {
  double _orbSize = 64.0;
  double _coreSize = 50.0;
  double get _orbRadius => _orbSize / 2.0;
  double _sideMargin = 12.0;
  double _dragSlop = 4.0;
  double _glideStartSpeed = 55.0;
  double _glideStopSpeed = 34.0;
  double _maxSpeed = 2200.0;

  late final ValueNotifier<_DropletState?> _dropletNotifier;
  late final Ticker _ticker;
  late final AnimationController _orbRippleCtrl;
  Timer? _singleTapTimer;
  DateTime _lastOrbTapAt = DateTime.fromMillisecondsSinceEpoch(0);
  Duration _lastTickElapsed = Duration.zero;
  int _activeDragSlot = -1;
  Offset _dragAccumDelta = Offset.zero;

  @override
  void initState() {
    super.initState();
    _dropletNotifier = ValueNotifier<_DropletState?>(null);
    _ticker = createTicker(_onTick);
    _orbRippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final adapt = DeviceAdaptation.of(context);
    _orbSize = adapt.orbSize;
    _coreSize = adapt.orbCoreSize;
    _sideMargin = adapt.orbSideMargin;
    _dragSlop = adapt.orbDragSlop;
    _glideStartSpeed = adapt.orbGlideStartSpeed;
    _glideStopSpeed = adapt.orbGlideStopSpeed;
    _maxSpeed = adapt.orbMaxSpeed;
  }

  @override
  void dispose() {
    _singleTapTimer?.cancel();
    _ticker.dispose();
    _orbRippleCtrl.dispose();
    _dropletNotifier.dispose();
    super.dispose();
  }

  void _handleOrbTap() {
    final now = DateTime.now();
    _orbRippleCtrl.forward(from: 0.0);
    if (now.difference(_lastOrbTapAt).inMilliseconds <= 280) {
      _singleTapTimer?.cancel();
      _singleTapTimer = null;
      _lastOrbTapAt = DateTime.fromMillisecondsSinceEpoch(0);
      widget.onTap(_currentOrbGlobalCenter());
      return;
    }
    _lastOrbTapAt = now;
    _singleTapTimer?.cancel();
    _singleTapTimer = Timer(const Duration(milliseconds: 250), () {
      _singleTapTimer = null;
      if (mounted) {
        widget.onPlayPause();
      }
    });
  }

  Offset _currentOrbGlobalCenter() {
    final current = _dropletNotifier.value;
    final defaultOffset = _clampSafeOffset(
      Offset(_arenaWidth - _orbSize - 8.0, _arenaHeight - _orbSize - 8.0),
    );
    final arenaLocalCenter = Offset(
      (current?.x ?? defaultOffset.dx) + _orbRadius,
      (current?.y ?? defaultOffset.dy) + _orbRadius,
    );
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      return box.localToGlobal(arenaLocalCenter);
    }
    return Offset(_arenaLeft + arenaLocalCenter.dx, _arenaTop + arenaLocalCenter.dy);
  }

  _PortalChord _computeChord(
    double cx,
    double cy,
    double dirX,
    double dirY,
    double w,
    double h,
  ) {
    final mag = _hypot(dirX, dirY);
    final ux = mag > 1e-6 ? dirX / mag : 1.0;
    final uy = mag > 1e-6 ? dirY / mag : 0.0;

    final txFwd = ux > 1e-6
        ? (w - cx) / ux
        : ux < -1e-6
            ? (0.0 - cx) / ux
            : double.infinity;
    final tyFwd = uy > 1e-6
        ? (h - cy) / uy
        : uy < -1e-6
            ? (0.0 - cy) / uy
            : double.infinity;
    final tExit = math.min(txFwd, tyFwd);

    final txBack = ux > 1e-6
        ? cx / ux
        : ux < -1e-6
            ? (cx - w) / ux
            : double.infinity;
    final tyBack = uy > 1e-6
        ? cy / uy
        : uy < -1e-6
            ? (cy - h) / uy
            : double.infinity;
    final tEntry = math.min(txBack, tyBack);

    final safeExit = tExit.isFinite ? tExit : 0.0;
    final safeEntry = tEntry.isFinite ? tEntry : 0.0;
    final length = math.max(1.0, safeExit + safeEntry);

    return _PortalChord(
      tExit: safeExit,
      tEntry: safeEntry,
      length: length,
      ux: ux,
      uy: uy,
    );
  }

  ({double cx, double cy, double ux, double uy}) _wrapCenterAlongLine(
    double cx,
    double cy,
    double dirX,
    double dirY,
    double w,
    double h, {
    double margin = 0.0,
  }) {
    final chord = _computeChord(cx, cy, dirX, dirY, w, h);
    var ncx = cx;
    var ncy = cy;

    if (chord.tExit < -margin) {
      final k = ((-chord.tExit) / chord.length).floor() + 1;
      ncx -= k * chord.length * chord.ux;
      ncy -= k * chord.length * chord.uy;
    } else if (chord.tEntry < -margin) {
      final k = ((-chord.tEntry) / chord.length).floor() + 1;
      ncx += k * chord.length * chord.ux;
      ncy += k * chord.length * chord.uy;
    }

    ncx = ncx.clamp(-margin, w + margin);
    ncy = ncy.clamp(-margin, h + margin);
    return (cx: ncx, cy: ncy, ux: chord.ux, uy: chord.uy);
  }

  double get _arenaLeft => _sideMargin * 0.5;
  double get _arenaTop => widget.topInset + 8.0;
  double get _arenaWidth => math.max(_orbSize, widget.maxWidth - _arenaLeft * 2);
  double get _arenaHeight => math.max(
        _orbSize,
        widget.maxHeight - _arenaTop - widget.bottomInset - 82.0,
      );

  Offset _clampSafeOffset(Offset raw) {
    final minX = _sideMargin * 0.5;
    final maxX = math.max(minX, _arenaWidth - _orbSize - _sideMargin * 0.5);
    const minY = 4.0;
    final maxY = math.max(minY, _arenaHeight - _orbSize - 4.0);

    return Offset(
      raw.dx.clamp(minX, maxX),
      raw.dy.clamp(minY, maxY),
    );
  }

  Offset _resolveSafeSettleTarget(double x, double y, double dirX, double dirY) {
    final copies = _getWrapCopies(x, y, dirX, dirY);

    var bestCopy = copies.first;
    var bestTarget = _clampSafeOffset(bestCopy);
    var bestDist = (bestTarget - bestCopy).distance;

    for (int i = 1; i < copies.length; i++) {
      final c = copies[i];
      final t = _clampSafeOffset(c);
      final d = (t - c).distance;
      if (d < bestDist) {
        bestDist = d;
        bestCopy = c;
        bestTarget = t;
      }
    }
    return bestCopy;
  }

  Offset _stabilizeVelocity(double vx, double vy) {
    final rawSpeed = _hypot(vx, vy);
    if (rawSpeed <= 0.001) return Offset.zero;
    var nvx = vx;
    var nvy = vy;
    final axisThreshold = math.tan(6.0 * math.pi / 180.0);
    if (nvx.abs() > 0 && nvy.abs() / nvx.abs() <= axisThreshold) {
      nvy = 0.0;
    } else if (nvy.abs() > 0 && nvx.abs() / nvy.abs() <= axisThreshold) {
      nvx = 0.0;
    }
    final speed = _hypot(nvx, nvy);
    if (speed > _maxSpeed) {
      final r = _maxSpeed / speed;
      nvx *= r;
      nvy *= r;
    }
    return Offset(nvx, nvy);
  }

  void _startMotion(_DropletState state) {
    _dropletNotifier.value = state;
    if (state.phase == _DropletPhase.glide || state.phase == _DropletPhase.settle) {
      if (!_ticker.isActive) {
        _lastTickElapsed = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final current = _dropletNotifier.value;
    if (current == null ||
        (current.phase != _DropletPhase.glide && current.phase != _DropletPhase.settle)) {
      _ticker.stop();
      return;
    }

    final dt = _lastTickElapsed == Duration.zero
        ? (1.0 / 60.0)
        : ((elapsed - _lastTickElapsed).inMicroseconds / 1000000.0).clamp(0.001, 0.05);
    _lastTickElapsed = elapsed;

    final w = _arenaWidth;
    final h = _arenaHeight;

    if (current.phase == _DropletPhase.glide) {
      final dirX = _hypot(current.vx, current.vy) > 1e-4 ? current.vx : current.dirX;
      final dirY = _hypot(current.vx, current.vy) > 1e-4 ? current.vy : current.dirY;
      final wrapped = _wrapCenterAlongLine(
        current.x + _orbRadius + current.vx * dt,
        current.y + _orbRadius + current.vy * dt,
        dirX,
        dirY,
        w,
        h,
      );
      final nextX = wrapped.cx - _orbRadius;
      final nextY = wrapped.cy - _orbRadius;

      final decay = math.exp(-1.45 * dt);
      final nvx = current.vx * decay;
      final nvy = current.vy * decay;
      final speed = _hypot(nvx, nvy);

      if (speed < _glideStopSpeed) {
        final settleStart = _resolveSafeSettleTarget(nextX, nextY, wrapped.ux, wrapped.uy);
        final target = _clampSafeOffset(settleStart);
        if ((target - settleStart).distance < 0.75) {
          _dropletNotifier.value = _DropletState(
            x: target.dx,
            y: target.dy,
            dirX: wrapped.ux,
            dirY: wrapped.uy,
          );
          _ticker.stop();
          return;
        }
        _dropletNotifier.value = _DropletState(
          x: settleStart.dx,
          y: settleStart.dy,
          dirX: wrapped.ux,
          dirY: wrapped.uy,
          phase: _DropletPhase.settle,
        );
        return;
      }

      _dropletNotifier.value = _DropletState(
        x: nextX,
        y: nextY,
        vx: nvx,
        vy: nvy,
        dirX: wrapped.ux,
        dirY: wrapped.uy,
        phase: _DropletPhase.glide,
      );
      return;
    }

    // Smooth buoyant settle inside clickable bounds
    final target = _clampSafeOffset(Offset(current.x, current.y));
    final alpha = 1.0 - math.exp(-15.0 * dt);
    final nextX = current.x + (target.dx - current.x) * alpha;
    final nextY = current.y + (target.dy - current.y) * alpha;
    if ((Offset(target.dx, target.dy) - Offset(nextX, nextY)).distance < 0.6) {
      _dropletNotifier.value = _DropletState(
        x: target.dx,
        y: target.dy,
        dirX: current.dirX,
        dirY: current.dirY,
      );
      _ticker.stop();
      return;
    }
    _dropletNotifier.value = _DropletState(
      x: nextX,
      y: nextY,
      dirX: current.dirX,
      dirY: current.dirY,
      phase: _DropletPhase.settle,
    );
  }

  List<Offset> _getWrapCopies(
    double x,
    double y,
    double dirX,
    double dirY, {
    bool preservePrimaryOutside = false,
  }) {
    final w = _arenaWidth;
    final h = _arenaHeight;
    final rawCx = x + _orbRadius;
    final rawCy = y + _orbRadius;
    final primary = preservePrimaryOutside
        ? _wrapCenterAlongLine(rawCx, rawCy, dirX, dirY, w, h, margin: 14.0)
        : _wrapCenterAlongLine(rawCx, rawCy, dirX, dirY, w, h);
    final chord = _computeChord(primary.cx, primary.cy, primary.ux, primary.uy, w, h);

    final copies = <Offset>[Offset(primary.cx - _orbRadius, primary.cy - _orbRadius)];
    if (chord.tExit < _orbRadius + 0.5) {
      copies.add(
        Offset(
          primary.cx - chord.length * primary.ux - _orbRadius,
          primary.cy - chord.length * primary.uy - _orbRadius,
        ),
      );
    }
    if (chord.tEntry < _orbRadius + 0.5) {
      copies.add(
        Offset(
          primary.cx + chord.length * primary.ux - _orbRadius,
          primary.cy + chord.length * primary.uy - _orbRadius,
        ),
      );
    }
    return copies;
  }

  Matrix4 _computeDeformMatrix(double vx, double vy) {
    final speed = _hypot(vx, vy);
    if (speed < 25.0) return Matrix4.identity();
    final stretch = math.min(0.18, speed / 6000.0);
    final scaleX = 1.0 + stretch;
    final scaleY = 1.0 / math.sqrt(scaleX);
    final angle = math.atan2(vy, vx);
    return Matrix4.identity()
      ..rotateZ(angle)
      ..scale(scaleX, scaleY)
      ..rotateZ(-angle);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final defaultOffset = _clampSafeOffset(
      Offset(
        _arenaWidth - _orbSize - 8.0,
        _arenaHeight - _orbSize - 8.0,
      ),
    );

    final orbVisual = RepaintBoundary(
      child: SizedBox(
        width: _orbSize,
        height: _orbSize,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            // Progress Ring isolated in its own ValueListenableBuilder
            ValueListenableBuilder<int>(
              valueListenable: widget.currentTimeListenable,
              builder: (context, pos, _) {
                return ValueListenableBuilder<int>(
                  valueListenable: widget.durationListenable,
                  builder: (context, dur, _) {
                    final progress = dur > 0 ? (pos / dur).clamp(0.0, 1.0) : 0.0;
                    return CustomPaint(
                      size: Size(_orbSize, _orbSize),
                      painter: _CircularProgressRingPainter(
                        progress: progress,
                        trackColor:
                            AppTheme.primaryPurple.withOpacity(colors.isDark ? 0.24 : 0.2),
                        progressColor: AppTheme.primaryPurple,
                        fillColor: colors.surface.withOpacity(0.96),
                      ),
                    );
                  },
                );
              },
            ),

            // Inner Luminous Water-Droplet Core
            Container(
              width: _coreSize,
              height: _coreSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppTheme.primaryPurple, AppTheme.deepPurple],
                ),
                boxShadow: [
                  BoxShadow(
                    color: widget.isPlaying
                        ? AppTheme.primaryPurple.withOpacity(colors.isDark ? 0.6 : 0.35)
                        : Colors.black.withOpacity(colors.isDark ? 0.6 : 0.18),
                    blurRadius: widget.isPlaying ? 11 : 7,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    top: (_coreSize * 0.1).clamp(4.0, 7.0),
                    left: (_coreSize * 0.2).clamp(8.0, 14.0),
                    child: Container(
                      width: (_coreSize * 0.4).clamp(16.0, 24.0),
                      height: (_coreSize * 0.2).clamp(8.0, 12.0),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.32),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  Icon(
                    widget.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: (_coreSize * 0.56).clamp(24.0, 34.0),
                  ),
                ],
              ),
            ),

            // Purple water-wave pulse ring when tapping the droplet orb
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _orbRippleCtrl,
                  builder: (context, _) {
                    if (!_orbRippleCtrl.isAnimating) {
                      return const SizedBox.shrink();
                    }
                    final t = Curves.easeOutCubic.transform(_orbRippleCtrl.value);
                    final fade = (1.0 - t).clamp(0.0, 1.0);
                    final scale = 1.0 + 0.55 * t;
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppTheme.primaryPurple.withOpacity(0.75 * fade),
                            width: 2.0,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Positioned(
      left: _arenaLeft,
      top: _arenaTop,
      width: _arenaWidth,
      height: _arenaHeight,
      child: ClipRect(
        clipBehavior: Clip.hardEdge,
        child: ValueListenableBuilder<_DropletState?>(
          valueListenable: _dropletNotifier,
          child: orbVisual,
          builder: (context, droplet, child) {
            final current = droplet ??
                _DropletState(x: defaultOffset.dx, y: defaultOffset.dy);
            final dirX = _hypot(current.vx, current.vy) > 1e-4 ? current.vx : current.dirX;
            final dirY = _hypot(current.vx, current.vy) > 1e-4 ? current.vy : current.dirY;
            final copies = current.phase == _DropletPhase.glide
                ? _getWrapCopies(current.x, current.y, dirX, dirY)
                : <Offset>[Offset(current.x, current.y)];
            final deformMatrix = _computeDeformMatrix(current.vx, current.vy);

            // Map copies onto 4 stable keyed slots so whichever slot started a drag
            // stays mounted at copies[0] (the user's finger) and never cancels mid-drag!
            final List<Offset?> slotOffsets = List<Offset?>.filled(4, null);
            if (_activeDragSlot >= 0 && _activeDragSlot < 4) {
              slotOffsets[_activeDragSlot] = copies[0];
              int copyCursor = 1;
              for (int slot = 0; slot < 4 && copyCursor < copies.length; slot++) {
                if (slot == _activeDragSlot) continue;
                slotOffsets[slot] = copies[copyCursor++];
              }
            } else {
              for (int slot = 0; slot < copies.length && slot < 4; slot++) {
                slotOffsets[slot] = copies[slot];
              }
            }

            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                for (int slot = 0; slot < 4; slot++)
                  if (slotOffsets[slot] != null || slot == _activeDragSlot)
                    Positioned(
                      key: ValueKey('orb_slot_$slot'),
                      left: slotOffsets[slot]?.dx ?? current.x,
                      top: slotOffsets[slot]?.dy ?? current.y,
                      child: GestureDetector(
                        onPanStart: (_) {
                          if (_ticker.isActive) _ticker.stop();
                          _activeDragSlot = slot;
                          _dragAccumDelta = Offset.zero;
                          final touchedOffset = _clampSafeOffset(
                            slotOffsets[slot] ?? Offset(current.x, current.y),
                          );
                          _dropletNotifier.value = _DropletState(
                            x: touchedOffset.dx,
                            y: touchedOffset.dy,
                            dirX: current.dirX,
                            dirY: current.dirY,
                            phase: _DropletPhase.drag,
                          );
                        },
                        onPanUpdate: (details) {
                          final prev = _dropletNotifier.value ?? current;
                          _dragAccumDelta += details.delta;
                          var dirX = prev.dirX;
                          var dirY = prev.dirY;
                          if (_dragAccumDelta.distance >= _dragSlop) {
                            final mag = _dragAccumDelta.distance;
                            final rawDirX = _dragAccumDelta.dx / mag;
                            final rawDirY = _dragAccumDelta.dy / mag;
                            final blendX = prev.dirX * 0.45 + rawDirX * 0.55;
                            final blendY = prev.dirY * 0.45 + rawDirY * 0.55;
                            final bMag = _hypot(blendX, blendY);
                            if (bMag > 1e-4) {
                              dirX = blendX / bMag;
                              dirY = blendY / bMag;
                            }
                            _dragAccumDelta = Offset.zero;
                          }

                          final clamped = _clampSafeOffset(
                            Offset(
                              prev.x + details.delta.dx,
                              prev.y + details.delta.dy,
                            ),
                          );
                          _dropletNotifier.value = _DropletState(
                            x: clamped.dx,
                            y: clamped.dy,
                            vx: details.delta.dx * 24.0,
                            vy: details.delta.dy * 24.0,
                            dirX: dirX,
                            dirY: dirY,
                            phase: _DropletPhase.drag,
                          );
                        },
                        onPanEnd: (details) {
                          _activeDragSlot = -1;
                          _dragAccumDelta = Offset.zero;
                          final prev = _dropletNotifier.value ?? current;
                          final rawVel = details.velocity.pixelsPerSecond;
                          final stabilized = _stabilizeVelocity(rawVel.dx, rawVel.dy);
                          final speed = stabilized.distance;

                          final clamped = _clampSafeOffset(Offset(prev.x, prev.y));
                          final dirX = speed > 1e-4 ? stabilized.dx / speed : prev.dirX;
                          final dirY = speed > 1e-4 ? stabilized.dy / speed : prev.dirY;

                          if (speed >= _glideStartSpeed) {
                            _startMotion(
                              _DropletState(
                                x: clamped.dx,
                                y: clamped.dy,
                                vx: stabilized.dx,
                                vy: stabilized.dy,
                                dirX: dirX,
                                dirY: dirY,
                                phase: _DropletPhase.glide,
                              ),
                            );
                          } else {
                            _startMotion(
                              _DropletState(
                                x: clamped.dx,
                                y: clamped.dy,
                                dirX: dirX,
                                dirY: dirY,
                              ),
                            );
                          }
                        },
                        onPanCancel: () {
                          if (_activeDragSlot != slot) return;
                          _activeDragSlot = -1;
                          _dragAccumDelta = Offset.zero;
                          final prev = _dropletNotifier.value ?? current;
                          final clamped = _clampSafeOffset(Offset(prev.x, prev.y));
                          _startMotion(
                            _DropletState(
                              x: clamped.dx,
                              y: clamped.dy,
                              dirX: prev.dirX,
                              dirY: prev.dirY,
                            ),
                          );
                        },
                        onTap: _handleOrbTap,
                      onLongPress: () {
                        _singleTapTimer?.cancel();
                        _singleTapTimer = null;
                        _orbRippleCtrl.forward(from: 0.0);
                        widget.onTap(_currentOrbGlobalCenter());
                      },
                      child: Transform(
                        alignment: Alignment.center,
                        transform: deformMatrix,
                        child: child,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CircularProgressRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color progressColor;
  final Color fillColor;

  _CircularProgressRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.fillColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const strokeWidth = 3.5;
    final radius = (size.width - strokeWidth) / 2;

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, fillPaint);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final progressPaint = Paint()
        ..color = progressColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      final sweepAngle = 2 * math.pi * progress;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweepAngle,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CircularProgressRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.fillColor != fillColor;
  }
}
