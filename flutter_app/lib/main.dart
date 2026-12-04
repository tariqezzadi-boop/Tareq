// lib/main.dart
// Viorik — Flutter + JUCE 8 (8.0.17) Cross-Platform Audio Player (Android & iOS)
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/audio/native_audio_bridge.dart';
import 'core/responsive/device_adaptation.dart';
import 'core/theme/app_theme.dart';
import 'data/datasources/local_music_datasource.dart';
import 'presentation/screens/main_navigation_screen.dart';
import 'presentation/screens/splash_screen.dart';

Future<void> main() async {
  runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      unawaited(
        NativeAudioBridge.instance.recordCrashReport(
          '[FLUTTER ERROR]\n${details.exceptionAsString()}\n${details.stack ?? ''}',
        ),
      );
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      unawaited(
        NativeAudioBridge.instance.recordCrashReport(
          '[DART PLATFORM ERROR]\n$error\n$stack',
        ),
      );
      return true;
    };

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
      ),
    );
    runApp(const ViorikApp());
  }, (Object error, StackTrace stack) {
    unawaited(
      NativeAudioBridge.instance.recordCrashReport(
        '[ZONE UNCAUGHT ERROR]\n$error\n$stack',
      ),
    );
  });
}

class ViorikApp extends StatefulWidget {
  const ViorikApp({super.key});

  @override
  State<ViorikApp> createState() => _ViorikAppState();
}

class _ViorikAppState extends State<ViorikApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final LocalMusicDataSource _prefsSource = LocalMusicDataSource();
  String _themePreference = 'system';
  String _languagePreference = 'system';
  bool _prefsReady = false;
  bool _homeReady = false;
  bool _showSplash = true;
  bool _checkedCrashReport = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadPreferences();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initAudioEngineSafely());
    });
  }

  Future<void> _initAudioEngineSafely() async {
    try {
      await NativeAudioBridge.instance.init();
    } catch (e, st) {
      await NativeAudioBridge.instance.recordCrashReport('[MAIN_INIT_ERROR]\n$e\n$st');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (_themePreference == 'system' && mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (_languagePreference == 'system' && mounted) {
      setState(() {});
    }
  }

  Future<void> _loadPreferences() async {
    try {
      final themePref = await _prefsSource.getThemePreference();
      final langPref = await _prefsSource.getLanguagePreference();
      if (!mounted) return;
      setState(() {
        _themePreference = themePref;
        _languagePreference = langPref;
        _prefsReady = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _prefsReady = true);
    }
  }

  Future<void> _checkPreviousCrashReport() async {
    if (_checkedCrashReport || kIsWeb) return;
    _checkedCrashReport = true;
    final report = await NativeAudioBridge.instance.consumePreviousCrashReport();
    if (report == null || report.trim().isEmpty) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navContext = _navigatorKey.currentContext;
      if (!mounted || navContext == null) return;
      final isAr = _resolvedIsArabic;
      showDialog<void>(
        context: navContext,
        builder: (ctx) {
          return AlertDialog(
            title: Text(
              isAr ? 'تم رصد إغلاق غير متوقع' : 'Previous Crash Report',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: SelectableText(
                  report,
                  style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: report));
                  Navigator.of(ctx).pop();
                },
                child: Text(isAr ? 'نسخ التقرير' : 'Copy'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(isAr ? 'إغلاق' : 'Close'),
              ),
            ],
          );
        },
      );
    });
  }

  ThemeMode get _resolvedThemeMode {
    switch (_themePreference) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  bool get _resolvedIsArabic {
    if (_languagePreference == 'ar') return true;
    if (_languagePreference == 'en') return false;
    final deviceLang =
        WidgetsBinding.instance.platformDispatcher.locale.languageCode.toLowerCase();
    return deviceLang.startsWith('ar');
  }

  Future<void> _updateThemePreference(String pref) async {
    setState(() => _themePreference = pref);
    await _prefsSource.saveThemePreference(pref);
  }

  Future<void> _updateLanguagePreference(String pref) async {
    setState(() => _languagePreference = pref);
    await _prefsSource.saveLanguagePreference(pref);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Viorik',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: _resolvedThemeMode,
      builder: (context, child) {
        return DeviceAdaptation.wrap(
          context: context,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: Stack(
        children: [
          MainNavigationScreen(
            isArabic: _resolvedIsArabic,
            themePreference: _themePreference,
            languagePreference: _languagePreference,
            onThemePreferenceChanged: _updateThemePreference,
            onLanguagePreferenceChanged: _updateLanguagePreference,
            onInitialReady: () {
              if (mounted && !_homeReady) {
                setState(() => _homeReady = true);
                unawaited(_checkPreviousCrashReport());
              }
            },
          ),
          if (_showSplash)
            SplashScreen(
              isReady: _prefsReady && _homeReady,
              onFinished: () {
                if (mounted) {
                  setState(() => _showSplash = false);
                }
              },
            ),
        ],
      ),
    );
  }
}
