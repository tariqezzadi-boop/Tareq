import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/responsive/device_adaptation.dart';
import '../../core/theme/app_theme.dart';

class SplashScreen extends StatefulWidget {
  final bool isReady;
  final VoidCallback onFinished;

  const SplashScreen({
    super.key,
    required this.isReady,
    required this.onFinished,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _logoDropY;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _titleOpacity;
  late final Animation<double> _titleSlideY;
  bool _exiting = false;
  bool _firstFramePainted = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..forward();

    _logoDropY = Tween<double>(begin: -18.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.45, curve: Curves.easeOutBack),
      ),
    );
    _logoScale = Tween<double>(begin: 0.78, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.50, curve: Curves.easeOutBack),
      ),
    );
    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.25, curve: Curves.easeOut),
      ),
    );
    _titleOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.20, 0.60, curve: Curves.easeOut),
      ),
    );
    _titleSlideY = Tween<double>(begin: 8.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.20, 0.62, curve: Curves.easeOutCubic),
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _firstFramePainted = true;
      if (widget.isReady) {
        _beginExit();
      }
    });

    Future.delayed(const Duration(milliseconds: 2400), () {
      if (mounted && !_exiting) {
        _beginExit();
      }
    });
  }

  @override
  void didUpdateWidget(covariant SplashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isReady && !oldWidget.isReady && _firstFramePainted) {
      _beginExit();
    }
  }

  void _beginExit() {
    if (!mounted || _exiting) return;
    setState(() => _exiting = true);
    Future.delayed(const Duration(milliseconds: 260), () {
      if (mounted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _buildRippleRing({
    required double t,
    required double start,
    required double baseSize,
    required double maxSpread,
    required double strokeWidth,
  }) {
    final progress = ((t - start) / (1.0 - start)).clamp(0.0, 1.0);
    if (progress <= 0.0 || progress >= 1.0) return const SizedBox.shrink();
    final eased = Curves.easeOutCubic.transform(progress);
    final size = baseSize + maxSpread * eased;
    final alpha = (1.0 - eased) * 0.48;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppTheme.primaryPurple.withOpacity(alpha),
          width: strokeWidth,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final adapt = DeviceAdaptation.of(context);
    final logoSize = adapt.dp(120).clamp(100.0, 148.0);
    final borderRadius = adapt.dp(34).clamp(28.0, 42.0);
    final ringStroke = adapt.snap(1.4).clamp(0.8, 2.0);

    return IgnorePointer(
      ignoring: _exiting,
      child: AnimatedOpacity(
        opacity: _exiting ? 0.0 : 1.0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        child: AnimatedScale(
          scale: _exiting ? 1.04 : 1.0,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          child: Scaffold(
            backgroundColor: AppTheme.background,
            body: Container(
              width: double.infinity,
              height: double.infinity,
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0.0, -0.06),
                  radius: 0.9,
                  colors: [
                    Color(0xFF1E1038),
                    Color(0xFF0C0716),
                    AppTheme.background,
                  ],
                ),
              ),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final t = _controller.value;
                  final floatDy =
                      math.sin(t * math.pi * 2.5) * adapt.dp(3.5) * (t > 0.35 ? 1.0 : 0.0);
                  final sheenPos = ((t - 0.25) / 0.50).clamp(-0.5, 1.5);

                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: logoSize + adapt.dp(96),
                        height: logoSize + adapt.dp(96),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Concentric water-surface ripple waves
                            _buildRippleRing(
                              t: t,
                              start: 0.14,
                              baseSize: logoSize,
                              maxSpread: adapt.dp(94),
                              strokeWidth: ringStroke,
                            ),
                            _buildRippleRing(
                              t: t,
                              start: 0.30,
                              baseSize: logoSize,
                              maxSpread: adapt.dp(78),
                              strokeWidth: ringStroke,
                            ),
                            _buildRippleRing(
                              t: t,
                              start: 0.48,
                              baseSize: logoSize,
                              maxSpread: adapt.dp(62),
                              strokeWidth: ringStroke,
                            ),

                            // Luminous Water Droplet Emblem with float + glossy sheen
                            Transform.translate(
                              offset: Offset(0, _logoDropY.value + floatDy),
                              child: Opacity(
                                opacity: _logoOpacity.value,
                                child: Transform.scale(
                                  scale: _logoScale.value,
                                  child: Container(
                                    width: logoSize,
                                    height: logoSize,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(borderRadius),
                                      border: Border.all(
                                        color: AppTheme.primaryPurple.withOpacity(0.55),
                                        width: adapt.snap(1.5).clamp(1.0, 2.0),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppTheme.primaryPurple.withOpacity(0.45),
                                          blurRadius: 34,
                                          spreadRadius: 2,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(borderRadius - 1),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Image.asset(
                                            'assets/images/viorik_logo.png',
                                            fit: BoxFit.cover,
                                            cacheWidth: 256,
                                            cacheHeight: 256,
                                            errorBuilder: (_, __, ___) => Container(
                                              decoration: const BoxDecoration(
                                                gradient: LinearGradient(
                                                  begin: Alignment.topLeft,
                                                  end: Alignment.bottomRight,
                                                  colors: [
                                                    AppTheme.primaryPurple,
                                                    AppTheme.deepPurple,
                                                  ],
                                                ),
                                              ),
                                              child: Icon(
                                                Icons.water_drop_rounded,
                                                color: Colors.white,
                                                size: logoSize * 0.5,
                                              ),
                                            ),
                                          ),
                                          // Diagonal liquid light sweep
                                          if (sheenPos > -0.3 && sheenPos < 1.3)
                                            FractionalTranslation(
                                              translation: Offset(sheenPos * 1.6 - 0.8, 0),
                                              child: Transform.rotate(
                                                angle: -0.45,
                                                child: Container(
                                                  width: logoSize * 0.35,
                                                  decoration: BoxDecoration(
                                                    gradient: LinearGradient(
                                                      colors: [
                                                        Colors.white.withOpacity(0.0),
                                                        Colors.white.withOpacity(0.22),
                                                        Colors.white.withOpacity(0.0),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: adapt.dp(10).clamp(6.0, 16.0)),
                      Transform.translate(
                        offset: Offset(0, _titleSlideY.value),
                        child: Opacity(
                          opacity: _titleOpacity.value,
                          child: Column(
                            children: [
                              Text(
                                'Viorik',
                                style: TextStyle(
                                  fontSize: adapt.dp(30).clamp(25.0, 36.0),
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 2.0,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(height: adapt.dp(14).clamp(10.0, 18.0)),
                              // Minimal harmonic sonic wave pulse bars
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: List.generate(5, (i) {
                                  final phase = (t * 3.2 - i * 0.28) * math.pi * 2;
                                  final norm = (math.sin(phase) + 1.0) / 2.0;
                                  final barH = adapt.dp(6.0 + norm * 14.0).clamp(5.0, 22.0);
                                  return Container(
                                    margin: EdgeInsets.symmetric(
                                      horizontal: adapt.dp(2.5).clamp(2.0, 4.0),
                                    ),
                                    width: adapt.dp(3.2).clamp(2.5, 4.2),
                                    height: barH,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(99),
                                      gradient: const LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0xFFE9D5FF),
                                          AppTheme.primaryPurple,
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
