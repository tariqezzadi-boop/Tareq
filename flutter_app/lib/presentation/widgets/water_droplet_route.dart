import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

/// Custom transparent PageRoute that opens FullPlayerScreen with a Viorik-purple
/// water-droplet radial reveal from [originGlobalOffset], keeps the underlying
/// screen visible (opaque = false), and supports 1:1 finger-tracked interactive
/// droplet contraction back to [originGlobalOffset] with zero sideways slide.
class WaterDropletRevealRoute<T> extends PageRoute<T> {
  final WidgetBuilder builder;
  final Offset? originGlobalOffset;

  bool _interactiveDragging = false;

  WaterDropletRevealRoute({
    required this.builder,
    this.originGlobalOffset,
    super.settings,
  });

  static WaterDropletRevealRoute<dynamic>? maybeOf(BuildContext context) {
    final route = ModalRoute.of(context);
    return route is WaterDropletRevealRoute ? route : null;
  }

  @override
  bool get opaque => false;

  @override
  bool get barrierDismissible => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 270);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 210);

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => false;

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  void startInteractiveDismiss() {
    if (_interactiveDragging) return;
    _interactiveDragging = true;
    navigator?.didStartUserGesture();
    controller?.stop();
  }

  void updateInteractiveDismiss(double progress) {
    if (!_interactiveDragging) {
      startInteractiveDismiss();
    }
    controller?.value = progress.clamp(0.02, 1.0);
  }

  void endInteractiveDismiss({
    required double velocityPixelsPerSec,
    required double dismissVelocityThreshold,
  }) {
    if (!_interactiveDragging) return;
    _interactiveDragging = false;
    final ctrl = controller;
    navigator?.didStopUserGesture();
    if (ctrl == null) return;

    final shouldDismiss =
        velocityPixelsPerSec >= dismissVelocityThreshold || ctrl.value < 0.56;

    if (shouldDismiss) {
      navigator?.pop();
    } else {
      ctrl.animateTo(
        1.0,
        duration: const Duration(milliseconds: 190),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void cancelInteractiveDismiss() {
    if (!_interactiveDragging) return;
    _interactiveDragging = false;
    navigator?.didStopUserGesture();
    controller?.animateTo(
      1.0,
      duration: const Duration(milliseconds: 190),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth > 0
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width;
        final height = constraints.maxHeight > 0
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height;

        final rawOrigin = originGlobalOffset ?? Offset(width - 46.0, height - 126.0);
        final origin = Offset(
          rawOrigin.dx.clamp(0.0, width),
          rawOrigin.dy.clamp(0.0, height),
        );

        final maxRadius = _farthestCornerDistance(origin, Size(width, height));
        const minRadius = 24.0;

        return AnimatedBuilder(
          animation: animation,
          child: RepaintBoundary(child: child),
          builder: (context, builtChild) {
            final rawT = animation.value.clamp(0.0, 1.0);
            final double t;
            if (_interactiveDragging) {
              t = rawT;
            } else if (animation.status == AnimationStatus.reverse) {
              t = Curves.easeInOutCubic.transform(rawT);
            } else {
              t = const Cubic(0.16, 1.0, 0.30, 1.0).transform(rawT);
            }

            final radius = minRadius + (maxRadius - minRadius) * t;
            final edgeIntensity =
                (1.0 - ((t - 0.84) / 0.16).clamp(0.0, 1.0)) *
                    (t / 0.08).clamp(0.0, 1.0);
            final backdropOpacity = 0.12 * t;

            return Stack(
              fit: StackFit.expand,
              children: [
                if (backdropOpacity > 0.001)
                  IgnorePointer(
                    child: ColoredBox(
                      color: const Color(0xFF0C0716).withOpacity(backdropOpacity),
                    ),
                  ),
                ClipOval(
                  clipper: _CircleRevealRectClipper(
                    center: origin,
                    radius: radius,
                  ),
                  child: builtChild,
                ),
                if (edgeIntensity > 0.01)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _WaterDropletRimPainter(
                        center: origin,
                        radius: radius,
                        progress: t,
                        intensity: edgeIntensity,
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  static double _farthestCornerDistance(Offset origin, Size size) {
    final dx = math.max(origin.dx, size.width - origin.dx);
    final dy = math.max(origin.dy, size.height - origin.dy);
    return math.sqrt(dx * dx + dy * dy) + 12.0;
  }
}

class _CircleRevealRectClipper extends CustomClipper<Rect> {
  final Offset center;
  final double radius;

  const _CircleRevealRectClipper({
    required this.center,
    required this.radius,
  });

  @override
  Rect getClip(Size size) {
    return Rect.fromCircle(center: center, radius: math.max(0.0, radius));
  }

  @override
  bool shouldReclip(covariant _CircleRevealRectClipper oldClipper) {
    return oldClipper.center != center || oldClipper.radius != radius;
  }
}

class _WaterDropletRimPainter extends CustomPainter {
  final Offset center;
  final double radius;
  final double progress;
  final double intensity;

  const _WaterDropletRimPainter({
    required this.center,
    required this.radius,
    required this.progress,
    required this.intensity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (radius <= 0.0 || intensity <= 0.01) return;

    // Outer soft purple water glow matching Viorik droplet logo (#7C3AED / #A855F7)
    final outerGlowPaint = Paint()
      ..color = AppTheme.deepPurple.withOpacity(0.32 * intensity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10.0;
    canvas.drawCircle(center, radius, outerGlowPaint);

    // Crisp luminous purple droplet rim
    final rimPaint = Paint()
      ..color = AppTheme.primaryPurple.withOpacity(0.85 * intensity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;
    canvas.drawCircle(center, radius, rimPaint);

    // Concentric leading water-wave ring ahead of the droplet edge
    final waveOffset = 10.0 + (1.0 - progress) * 18.0;
    final wavePaint = Paint()
      ..color = AppTheme.primaryPurple.withOpacity(0.42 * intensity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, radius + waveOffset, wavePaint);
  }

  @override
  bool shouldRepaint(covariant _WaterDropletRimPainter oldDelegate) {
    return oldDelegate.center != center ||
        oldDelegate.radius != radius ||
        oldDelegate.progress != progress ||
        oldDelegate.intensity != intensity;
  }
}

/// Interactive Viorik-purple concentric water-wave surface for track items & buttons.
/// Emits a lightweight ripple wave right from the finger tap point and provides
/// the tap's global [Offset] so FullPlayer can expand straight out of the tap spot.
class WaterRippleSurface extends StatefulWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final void Function(Offset globalTapPosition) onTap;

  const WaterRippleSurface({
    super.key,
    required this.child,
    required this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
  });

  @override
  State<WaterRippleSurface> createState() => _WaterRippleSurfaceState();
}

class _WaterRippleSurfaceState extends State<WaterRippleSurface>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rippleCtrl;
  Offset? _localTapOffset;
  Offset? _globalTapOffset;

  @override
  void initState() {
    super.initState();
    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _rippleCtrl.dispose();
    super.dispose();
  }

  void _triggerRipple(Offset localPos, Offset globalPos) {
    _localTapOffset = localPos;
    _globalTapOffset = globalPos;
    _rippleCtrl.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) {
          _triggerRipple(details.localPosition, details.globalPosition);
        },
        onTap: () {
          final box = context.findRenderObject() as RenderBox?;
          final fallbackCenter = box != null && box.hasSize
              ? box.localToGlobal(box.size.center(Offset.zero))
              : Offset.zero;
          widget.onTap(_globalTapOffset ?? fallbackCenter);
        },
        child: Stack(
          children: [
            widget.child,
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _rippleCtrl,
                  builder: (context, _) {
                    if (!_rippleCtrl.isAnimating || _localTapOffset == null) {
                      return const SizedBox.shrink();
                    }
                    return CustomPaint(
                      painter: _TapWaterWavePainter(
                        center: _localTapOffset!,
                        progress: _rippleCtrl.value,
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
  }
}

class _TapWaterWavePainter extends CustomPainter {
  final Offset center;
  final double progress;

  const _TapWaterWavePainter({
    required this.center,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0));
    final maxR = math.max(size.width, size.height) * 0.92;
    final fade = (1.0 - t).clamp(0.0, 1.0);

    // Inner purple droplet wash
    final fillPaint = Paint()
      ..color = AppTheme.primaryPurple.withOpacity(0.18 * fade)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 14.0 + maxR * t, fillPaint);

    // Primary water wave ring
    final ring1 = Paint()
      ..color = AppTheme.primaryPurple.withOpacity(0.65 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawCircle(center, 10.0 + maxR * t, ring1);

    // Trailing harmonic purple wave ring
    if (progress > 0.14) {
      final t2 = Curves.easeOutCubic
          .transform(((progress - 0.14) / 0.86).clamp(0.0, 1.0));
      final fade2 = (1.0 - t2).clamp(0.0, 1.0);
      final ring2 = Paint()
        ..color = AppTheme.deepPurple.withOpacity(0.50 * fade2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawCircle(center, 6.0 + maxR * 0.72 * t2, ring2);
    }
  }

  @override
  bool shouldRepaint(covariant _TapWaterWavePainter oldDelegate) {
    return oldDelegate.center != center || oldDelegate.progress != progress;
  }
}
