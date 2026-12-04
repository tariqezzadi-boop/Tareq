import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Adaptive viewport, DPI, density, and touch-sensitivity metrics derived
/// dynamically from the host device's [MediaQueryData].
class DeviceAdaptation {
  final double dpr;
  final double shortestSide;
  final double dpiScale;
  final double nativeTouchSlop;
  final double tunedTouchSlop;
  final TextScaler clampedTextScaler;
  final TextScaler tightTextScaler;

  const DeviceAdaptation._({
    required this.dpr,
    required this.shortestSide,
    required this.dpiScale,
    required this.nativeTouchSlop,
    required this.tunedTouchSlop,
    required this.clampedTextScaler,
    required this.tightTextScaler,
  });

  factory DeviceAdaptation.fromMediaQuery(MediaQueryData data) {
    final safeDpr = data.devicePixelRatio > 0
        ? data.devicePixelRatio.clamp(1.0, 4.5)
        : 2.0;
    final rawShortest = data.size.shortestSide;
    final safeShortest =
        (rawShortest.isFinite && rawShortest > 0) ? rawShortest : 390.0;

    // Adapts spacing, icons, and gesture distances smoothly across
    // custom Android Minimum Width DPI settings (e.g., 320dp -> 500dp)
    // and compact vs large phones.
    final scale = (safeShortest / 390.0).clamp(0.84, 1.22);

    // Preserve the OEM/hardware touch slop reported by Android ViewConfiguration
    // or iOS UIKit, normalized cleanly for crisp, responsive drag initiation.
    final osTouchSlop = data.gestureSettings.touchSlop ?? kTouchSlop;
    final densityBoost = (safeDpr / 3.0).clamp(0.88, 1.12);
    final effectiveSlop =
        (osTouchSlop * 0.72 * scale / densityBoost).clamp(6.0, 22.0);

    final rawFontScale = (data.textScaler.scale(14.0) / 14.0);
    final safeFontScale =
        rawFontScale.isFinite ? rawFontScale.clamp(0.85, 1.25) : 1.0;
    final safeTightFontScale =
        rawFontScale.isFinite ? rawFontScale.clamp(0.85, 1.12) : 1.0;

    return DeviceAdaptation._(
      dpr: safeDpr,
      shortestSide: safeShortest,
      dpiScale: scale,
      nativeTouchSlop: osTouchSlop,
      tunedTouchSlop: effectiveSlop,
      clampedTextScaler: TextScaler.linear(safeFontScale),
      tightTextScaler: TextScaler.linear(safeTightFontScale),
    );
  }

  static DeviceAdaptation of(BuildContext context) {
    final scoped =
        context.dependOnInheritedWidgetOfExactType<_DeviceAdaptationScope>();
    if (scoped != null) return scoped.adaptation;
    final data = MediaQuery.maybeOf(context);
    if (data == null) {
      return DeviceAdaptation.fromMediaQuery(const MediaQueryData());
    }
    return DeviceAdaptation.fromMediaQuery(data);
  }

  /// Wraps the root navigator/child inside MaterialApp.builder using raw OS
  /// MediaQuery metrics once, injecting tuned touch slop and safe font scaling.
  static Widget wrap({
    required BuildContext context,
    required Widget child,
  }) {
    final raw = MediaQuery.maybeOf(context) ?? const MediaQueryData();
    final adaptation = DeviceAdaptation.fromMediaQuery(raw);
    return _DeviceAdaptationScope(
      adaptation: adaptation,
      child: MediaQuery(
        data: raw.copyWith(
          textScaler: adaptation.clampedTextScaler,
          gestureSettings: DeviceGestureSettings(
            touchSlop: adaptation.tunedTouchSlop,
          ),
        ),
        child: child,
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is DeviceAdaptation &&
        other.dpr == dpr &&
        other.shortestSide == shortestSide &&
        other.dpiScale == dpiScale &&
        other.nativeTouchSlop == nativeTouchSlop &&
        other.tunedTouchSlop == tunedTouchSlop &&
        other.clampedTextScaler == clampedTextScaler;
  }

  @override
  int get hashCode => Object.hash(
        dpr,
        shortestSide,
        dpiScale,
        nativeTouchSlop,
        tunedTouchSlop,
        clampedTextScaler,
      );

  /// Scale a logical dp value proportionally to device DPI/shortestSide.
  double dp(double value) => value * dpiScale;

  /// Snap a stroke/border width to exact physical pixels for crisp edges
  /// on 2x / 2.75x / 3x / 4x displays.
  double snap(double logicalDp) => (logicalDp * dpr).roundToDouble() / dpr;

  /// Crisp 1-physical-pixel hairline stroke clamped cleanly across DPI tiers.
  double get hairlineStroke => (1.0 / dpr).clamp(0.35, 1.0);

  /// Outer horizontal padding tuned to device smallest width.
  double get horizontalPadding => (16.0 * dpiScale).clamp(12.0, 24.0);

  /// Bottom dock outer margin.
  double get dockMargin => (14.0 * dpiScale).clamp(10.0, 20.0);

  /// PageView horizontal swipe sensitivity scaled to device touch slop & DPI.
  double get pagerMinFlingDistance =>
      (tunedTouchSlop * 0.22 * dpiScale).clamp(2.0, 6.0);

  double get pagerMinFlingVelocity => (28.0 * dpiScale).clamp(20.0, 45.0);

  /// Settings sub-page interactive edge-back gesture thresholds.
  double subPagePopDistance(double containerWidth) =>
      math.max(tunedTouchSlop * 1.15, containerWidth * 0.055).clamp(14.0, 36.0);

  double get subPageFlickDistance => (tunedTouchSlop * 0.5).clamp(5.0, 14.0);

  double get subPageFlickVelocity => (95.0 * dpiScale).clamp(75.0, 145.0);

  /// Full-player vertical dismiss & cover swipe thresholds.
  double playerDismissDistance(double viewportHeight) =>
      (viewportHeight * 0.11).clamp(68.0, 125.0);

  double get playerDismissVelocity => (165.0 * dpiScale).clamp(130.0, 230.0);

  double coverSwipeDistance(double viewportWidth) =>
      math.max(tunedTouchSlop * 1.4, viewportWidth * 0.065).clamp(18.0, 40.0);

  double get coverSwipeVelocity => (90.0 * dpiScale).clamp(70.0, 135.0);

  /// Floating orb mini-player sizing & throw physics tuned to DPI & touch slop.
  double get orbSize => (64.0 * dpiScale).clamp(54.0, 76.0);

  double get orbCoreSize => (50.0 * dpiScale).clamp(42.0, 60.0);

  double get orbSideMargin => (12.0 * dpiScale).clamp(8.0, 18.0);

  double get orbDragSlop => (tunedTouchSlop * 0.32).clamp(3.0, 8.0);

  double get orbGlideStartSpeed => (55.0 * dpiScale).clamp(40.0, 80.0);

  double get orbGlideStopSpeed => (34.0 * dpiScale).clamp(24.0, 48.0);

  double get orbMaxSpeed => (2200.0 * dpiScale).clamp(1700.0, 2800.0);
}

class _DeviceAdaptationScope extends InheritedWidget {
  final DeviceAdaptation adaptation;

  const _DeviceAdaptationScope({
    required this.adaptation,
    required super.child,
  });

  @override
  bool updateShouldNotify(covariant _DeviceAdaptationScope oldWidget) {
    return oldWidget.adaptation != adaptation;
  }
}
