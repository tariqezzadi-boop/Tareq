import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Color;
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../domain/entities/track_entity.dart';
import 'notification_artwork.dart'
    if (dart.library.io) 'notification_artwork_io.dart';

class _EnvironmentPreset {
  final double baseWet;
  final double roomSize;
  final double damp;
  final double width;

  const _EnvironmentPreset({
    required this.baseWet,
    required this.roomSize,
    required this.damp,
    required this.width,
  });
}

/// Unified Cross-Platform Audio Engine (Android & iOS) powered by:
/// - `flutter_soloud` (`^5.5.0`): Streaming disk playback (`LoadMode.disk`) for
///   MP3/WAV/FLAC/OGG/OPUS/M4A/AAC, live speed + 432Hz/440Hz tuning,
///   9-band `parametricEqFilter`, `freeverbFilter` Environment + Reverb,
///   and automatic `limiterFilter` clipping guard when boosted/wet.
/// - `audio_service` (Android media notification, lockscreen & iOS Control Center)
/// - `audio_session` (Audio focus, interruptions & headphone unplug handling)
/// - `file_picker` (Cross-platform local audio import)
class NativeAudioBridge {
  NativeAudioBridge._internal();
  static final NativeAudioBridge instance = NativeAudioBridge._internal();

  static const MethodChannel _channel = MethodChannel('com.viorik.app/audio_engine');
  static const EventChannel _events = EventChannel('com.viorik.app/audio_events');

  static const List<double> _eqBandHz = [
    63.0,
    125.0,
    250.0,
    500.0,
    1000.0,
    2000.0,
    4000.0,
    8000.0,
    16000.0,
  ];

  static const Map<String, _EnvironmentPreset> _environmentPresets = {
    'normal': _EnvironmentPreset(baseWet: 0.00, roomSize: 0.25, damp: 0.65, width: 1.00),
    'room': _EnvironmentPreset(baseWet: 0.14, roomSize: 0.42, damp: 0.58, width: 1.00),
    'hall': _EnvironmentPreset(baseWet: 0.21, roomSize: 0.72, damp: 0.45, width: 1.00),
    'stadium': _EnvironmentPreset(baseWet: 0.27, roomSize: 0.88, damp: 0.35, width: 1.00),
    'plate': _EnvironmentPreset(baseWet: 0.17, roomSize: 0.58, damp: 0.30, width: 1.00),
    'studio': _EnvironmentPreset(baseWet: 0.09, roomSize: 0.32, damp: 0.70, width: 0.92),
  };

  final StreamController<AudioPlaybackState> _stateController =
      StreamController<AudioPlaybackState>.broadcast();
  Stream<AudioPlaybackState> get stateStream => _stateController.stream;

  final StreamController<bool> _permissionController =
      StreamController<bool>.broadcast();
  Stream<bool> get permissionGrantedStream => _permissionController.stream;

  VoidCallback? onSkipNext;
  VoidCallback? onSkipPrevious;
  VoidCallback? onStopped;

  _ViorikAudioHandler? _audioHandler;

  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _becomingNoisySub;
  StreamSubscription<StreamSoundEvent>? _soundEventSub;
  Timer? _positionPollTimer;
  Timer? _sleepTimer;

  AudioSource? _activeSource;
  SoundHandle? _activeHandle;

  Future<void>? _initFuture;
  Future<void>? _permissionFuture;
  int _playRequestToken = 0;
  bool _initialized = false;
  bool _hasLoadedSource = false;
  bool _isPlaying = false;
  bool _manualStopOrPause = false;
  bool _completionEmittedForTrack = false;
  double _currentSpeed = 1.0;
  double _currentReverbMultiplier = 1.0;
  String _currentQuality = '440Hz';
  String _currentPreset = 'normal';
  List<double> _manualEqBands = List<double>.filled(9, 0.0);
  TrackEntity? _currentTrack;
  int _lastDurationSeconds = 180;
  int _lastPositionSeconds = 0;
  int _lastUiEmitPosSeconds = -1;
  DateTime _lastSystemSyncAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool? _lastSyncedPlaying;
  Uri? _defaultArtworkUri;
  Uri? get defaultArtworkUri => _defaultArtworkUri;

  Future<void> _trace(String stage) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('writeBreadcrumb', {'stage': stage});
    } catch (_) {}
  }

  Future<void> recordCrashReport(String report) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('recordCrashReport', {'report': report});
    } catch (_) {}
  }

  Future<String?> consumePreviousCrashReport() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await _channel.invokeMethod<String>('consumePreviousCrashReport');
    } catch (_) {
      return null;
    }
  }

  Future<void> init() {
    if (_initialized) return Future.value();
    return _initFuture ??= _performInit();
  }

  Future<void> _performInit() async {
    try {
      // 1. Configure native iOS AVAudioSession & Android AudioAttributes
      await _trace('init:session');
      try {
        final session = await AudioSession.instance;
        await session.configure(const AudioSessionConfiguration.music());

        _interruptionSub ??= session.interruptionEventStream.listen((event) {
          if (event.begin) {
            pause();
          } else if (event.type == AudioInterruptionType.pause ||
              event.type == AudioInterruptionType.unknown) {
            play();
          }
        });

        _becomingNoisySub ??= session.becomingNoisyEventStream.listen((_) {
          pause();
        });
      } catch (e, st) {
        await recordCrashReport('[INIT:AUDIO_SESSION]\n$e\n$st');
      }

      // 2. Boot SoLoud Engine with stable high-throughput Android/iOS buffering (no lowLatency underruns)
      if (!kIsWeb) {
        await _trace('init:soloud');
        try {
          if (!SoLoud.instance.isInitialized) {
            await _initSoLoudSafely();
          }
          _syncSoLoudFilters();
        } catch (e, st) {
          await recordCrashReport('[INIT:SOLOUD]\n$e\n$st');
        }
      }

      // 3. Prepare droplet artwork (non-Android only; Android uses ic_stat_viorik without file:// artUri)
      await _trace('init:artwork');
      if (defaultTargetPlatform != TargetPlatform.android) {
        _defaultArtworkUri ??= await resolveDefaultNotificationArtworkUri();
      } else {
        _defaultArtworkUri = null;
      }
      if (_audioHandler == null) {
        await _trace('init:audio_service');
        try {
          String notificationIcon = 'drawable/ic_stat_viorik';
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
            try {
              final resolvedIcon = await _channel.invokeMethod<String>(
                'resolveNotificationIcon',
              );
              if (resolvedIcon != null && resolvedIcon.isNotEmpty) {
                notificationIcon = resolvedIcon;
              }
            } catch (_) {}
          }
          _audioHandler = await AudioService.init(
            builder: () => _ViorikAudioHandler(this),
            config: AudioServiceConfig(
              androidNotificationChannelId: 'com.viorik.app.channel.audio',
              androidNotificationChannelName: 'Viorik Playback',
              androidNotificationIcon: notificationIcon,
              notificationColor: const Color(0xFF8B5CF6),
              artDownscaleWidth: 192,
              artDownscaleHeight: 192,
              androidNotificationOngoing: false,
              androidStopForegroundOnPause: false,
            ),
          );
        } catch (e, st) {
          await recordCrashReport('[INIT:AUDIO_SERVICE]\n$e\n$st');
        }
      }

      // 4. Listen for Android storage permission grant callbacks from MainActivity.kt
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        _events.receiveBroadcastStream().listen((dynamic event) {
          if (!_permissionController.isClosed &&
              event is Map &&
              event['permissionsGranted'] == true) {
            _permissionController.add(true);
          }
        }, onError: (_) {});
      }

      // 5. Start lightweight 250ms transport position & completion watcher
      _positionPollTimer ??= Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => _pollSoLoudTransportState(),
      );

      _initialized = true;
      await _trace('ok');
    } finally {
      _initFuture = null;
    }
  }

  Future<void> _initSoLoudSafely() async {
    if (SoLoud.instance.isInitialized) return;
    try {
      await SoLoud.instance.init(
        sampleRate: 48000,
        bufferSize: 4096,
        channels: Channels.stereo,
        lowLatency: false,
      );
    } catch (_) {
      if (!SoLoud.instance.isInitialized) {
        await SoLoud.instance.init();
      }
    }
  }

  void _emitTrackCompleted() {
    if (_completionEmittedForTrack || _currentTrack == null) return;
    _completionEmittedForTrack = true;
    _isPlaying = false;
    _lastPositionSeconds = _lastDurationSeconds;
    _lastUiEmitPosSeconds = _lastDurationSeconds;
    _emitAndSyncSystemState(
      positionSeconds: _lastDurationSeconds,
      completed: true,
      forceSystemSync: true,
    );
  }

  void _pollSoLoudTransportState() {
    if (!_hasLoadedSource || !SoLoud.instance.isInitialized) return;
    final handle = _activeHandle;
    if (handle == null) return;

    bool valid = false;
    try {
      valid = SoLoud.instance.getIsValidVoiceHandle(handle);
    } catch (_) {
      valid = false;
    }

    if (!valid) {
      if (_isPlaying && !_manualStopOrPause) {
        _emitTrackCompleted();
      }
      return;
    }

    bool paused = false;
    int posSec = _lastPositionSeconds;
    try {
      paused = SoLoud.instance.getPause(handle);
      posSec = SoLoud.instance
          .getPosition(handle)
          .inSeconds
          .clamp(0, _lastDurationSeconds);
    } catch (_) {
      return;
    }

    final bool playingNow = !paused;
    if (playingNow != _isPlaying) {
      _isPlaying = playingNow;
      _lastPositionSeconds = posSec;
      _lastUiEmitPosSeconds = posSec;
      _emitAndSyncSystemState(
        positionSeconds: posSec,
        completed: false,
        forceSystemSync: true,
      );
      return;
    }

    if (!_isPlaying) return;
    _lastPositionSeconds = posSec;
    if (posSec != _lastUiEmitPosSeconds) {
      _lastUiEmitPosSeconds = posSec;
      _emitAndSyncSystemState(
        positionSeconds: posSec,
        completed: false,
      );
    }
  }

  Future<void> _unloadCurrentSource() async {
    await _soundEventSub?.cancel();
    _soundEventSub = null;
    final handle = _activeHandle;
    _activeHandle = null;
    if (handle != null && SoLoud.instance.isInitialized) {
      try {
        if (SoLoud.instance.getIsValidVoiceHandle(handle)) {
          await SoLoud.instance.stop(handle);
        }
      } catch (_) {}
    }
    final source = _activeSource;
    _activeSource = null;
    if (source != null && SoLoud.instance.isInitialized) {
      try {
        await SoLoud.instance.disposeSource(source);
      } catch (_) {}
    }
  }

  Future<String> _resolvePlayableFilePath(String rawUri) async {
    if (rawUri.isEmpty) return '';
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final resolved = await _channel.invokeMethod<String>(
          'resolvePlayablePath',
          {'uri': rawUri},
        );
        if (resolved != null && resolved.isNotEmpty) {
          return resolved;
        }
      } catch (_) {}
    }
    if (rawUri.startsWith('file://')) {
      return Uri.parse(rawUri).toFilePath();
    }
    return rawUri;
  }

  Future<void> playTrack(TrackEntity track) async {
    final requestToken = ++_playRequestToken;
    await init();
    if (requestToken != _playRequestToken) return;

    _currentTrack = track;
    _lastDurationSeconds = track.duration > 0 ? track.duration : 180;
    _lastPositionSeconds = 0;
    _lastUiEmitPosSeconds = -1;
    _completionEmittedForTrack = false;
    _manualStopOrPause = true;
    _hasLoadedSource = false;

    final rawUri = track.localFilePath ?? '';
    if (rawUri.isEmpty || kIsWeb) {
      await _unloadCurrentSource();
      _isPlaying = false;
      _emitAndSyncSystemState(
        positionSeconds: 0,
        completed: false,
        forceSystemSync: true,
      );
      return;
    }

    try {
      await _trace('playTrack:sessionActive');
      try {
        final session = await AudioSession.instance;
        await session.setActive(true);
      } catch (_) {}

      await _trace('playTrack:resolvePath');
      final playablePath = await _resolvePlayableFilePath(rawUri);
      if (requestToken != _playRequestToken) return;

      if (!SoLoud.instance.isInitialized) {
        await _trace('playTrack:soloudInit');
        await _initSoLoudSafely();
      }
      if (requestToken != _playRequestToken) return;

      await _trace('playTrack:unloadOld');
      await _unloadCurrentSource();
      if (requestToken != _playRequestToken) return;

      final dotIdx = playablePath.lastIndexOf('.');
      final extTag = (dotIdx >= 0 && dotIdx < playablePath.length - 1)
          ? playablePath.substring(dotIdx + 1).toLowerCase()
          : 'unknown';
      final useMemoryDecode =
          extTag == 'm4a' || extTag == 'aac' || extTag == 'mp4';
      await _trace('playTrack:loadFile:$extTag');
      final loadedSource = await SoLoud.instance.loadFile(
        playablePath,
        mode: useMemoryDecode ? LoadMode.memory : LoadMode.disk,
      );
      if (requestToken != _playRequestToken) {
        try {
          await SoLoud.instance.disposeSource(loadedSource);
        } catch (_) {}
        return;
      }

      _activeSource = loadedSource;
      final detectedDurationSec = SoLoud.instance.getLength(loadedSource).inSeconds;
      if (detectedDurationSec > 0) {
        _lastDurationSeconds = detectedDurationSec;
      }

      await _trace('playTrack:syncFilters');
      _syncSoLoudFilters();

      await _trace('playTrack:play');
      final handle = SoLoud.instance.play(
        loadedSource,
        volume: 1.0,
        paused: false,
      );
      try {
        SoLoud.instance.setRelativePlaySpeed(handle, _effectiveSpeed);
      } catch (_) {}

      _activeHandle = handle;
      _hasLoadedSource = true;
      _manualStopOrPause = false;

      _soundEventSub = loadedSource.soundEvents.listen((event) {
        if (requestToken != _playRequestToken) return;
        if (event.event == SoundEventType.handleIsNoMoreValid &&
            event.handle == _activeHandle &&
            !_manualStopOrPause) {
          _emitTrackCompleted();
        }
      });

      await _trace('playTrack:mediaItem');
      _audioHandler?.updateCurrentMediaItem(
        track: track,
        durationSeconds: _lastDurationSeconds,
      );

      await _trace('playTrack:syncState');
      _isPlaying = true;
      _emitAndSyncSystemState(
        positionSeconds: 0,
        completed: false,
        forceSystemSync: true,
      );
      await _trace('ok');
    } catch (e, st) {
      await recordCrashReport('[PLAY_TRACK_ERROR]\nURI=$rawUri\n$e\n$st');
      await _trace('ok');
      if (requestToken != _playRequestToken) return;
      _hasLoadedSource = false;
      _isPlaying = false;
      _emitAndSyncSystemState(
        positionSeconds: 0,
        completed: false,
        forceSystemSync: true,
      );
    }
  }

  Future<void> play() async {
    await init();
    if (_hasLoadedSource && SoLoud.instance.isInitialized) {
      try {
        final session = await AudioSession.instance;
        await session.setActive(true);
      } catch (_) {}

      final handle = _activeHandle;
      if (handle != null && SoLoud.instance.getIsValidVoiceHandle(handle)) {
        if (_completionEmittedForTrack) {
          SoLoud.instance.seek(handle, Duration.zero);
          _lastPositionSeconds = 0;
        }
        _completionEmittedForTrack = false;
        _manualStopOrPause = false;
        _syncSoLoudFilters();
        SoLoud.instance.setRelativePlaySpeed(handle, _effectiveSpeed);
        SoLoud.instance.setPause(handle, false);
        _isPlaying = true;
        _emitAndSyncSystemState(
          positionSeconds: _lastPositionSeconds,
          completed: false,
          forceSystemSync: true,
        );
        return;
      }

      final source = _activeSource;
      if (source != null) {
        _completionEmittedForTrack = false;
        _manualStopOrPause = false;
        _syncSoLoudFilters();
        final newHandle = SoLoud.instance.play(
          source,
          volume: 1.0,
          paused: false,
        );
        SoLoud.instance.setRelativePlaySpeed(newHandle, _effectiveSpeed);
        _activeHandle = newHandle;
        _lastPositionSeconds = 0;
        _isPlaying = true;
        _emitAndSyncSystemState(
          positionSeconds: 0,
          completed: false,
          forceSystemSync: true,
        );
        return;
      }
    }

    if (_currentTrack != null) {
      await playTrack(_currentTrack!);
    }
  }

  Future<void> pause() async {
    _manualStopOrPause = true;
    final handle = _activeHandle;
    if (handle != null && SoLoud.instance.isInitialized) {
      try {
        if (SoLoud.instance.getIsValidVoiceHandle(handle)) {
          SoLoud.instance.setPause(handle, true);
        }
      } catch (_) {}
    }
    _isPlaying = false;
    _emitAndSyncSystemState(
      positionSeconds: _lastPositionSeconds,
      completed: false,
      forceSystemSync: true,
    );
  }

  Future<void> stop({bool notifyUi = false}) async {
    _playRequestToken++;
    _manualStopOrPause = true;
    _hasLoadedSource = false;
    await _unloadCurrentSource();
    _isPlaying = false;
    _lastPositionSeconds = 0;
    _lastUiEmitPosSeconds = -1;
    _completionEmittedForTrack = false;
    try {
      final session = await AudioSession.instance;
      await session.setActive(false);
    } catch (_) {}
    _emitAndSyncSystemState(
      positionSeconds: 0,
      completed: false,
      forceSystemSync: true,
      stopped: true,
    );
    if (notifyUi) {
      onStopped?.call();
    }
  }

  Future<void> seekTo(int seconds) async {
    final clamped = seconds.clamp(0, _lastDurationSeconds);
    _completionEmittedForTrack = false;
    _lastPositionSeconds = clamped;
    _lastUiEmitPosSeconds = clamped;

    if (_hasLoadedSource && SoLoud.instance.isInitialized) {
      final handle = _activeHandle;
      try {
        if (handle != null && SoLoud.instance.getIsValidVoiceHandle(handle)) {
          SoLoud.instance.seek(handle, Duration(seconds: clamped));
        } else if (_activeSource != null) {
          final newHandle = SoLoud.instance.play(
            _activeSource!,
            volume: 1.0,
            paused: !_isPlaying,
          );
          SoLoud.instance.setRelativePlaySpeed(newHandle, _effectiveSpeed);
          SoLoud.instance.seek(newHandle, Duration(seconds: clamped));
          _activeHandle = newHandle;
        }
      } catch (_) {}
    }

    _emitAndSyncSystemState(
      positionSeconds: clamped,
      completed: false,
      forceSystemSync: true,
    );
  }

  Future<void> setSpeedAndQuality(double speed, String quality) async {
    _currentSpeed = speed.clamp(0.50, 1.50);
    _currentQuality = quality == '432Hz' ? '432Hz' : '440Hz';
    await init();
    _syncSoLoudFilters();
    _emitAndSyncSystemState(
      positionSeconds: _lastPositionSeconds,
      completed: false,
    );
  }

  Future<void> setEqualizerAndReverb(String preset, double reverbMultiplier) async {
    _currentPreset = preset.toLowerCase();
    _currentReverbMultiplier = reverbMultiplier.clamp(0.0, 2.0);
    await init();
    _syncSoLoudFilters();
  }

  Future<void> setManualEqualizer(List<double> bandsDb) async {
    _manualEqBands = List<double>.generate(
      9,
      (i) => i < bandsDb.length ? bandsDb[i].clamp(-12.0, 12.0) : 0.0,
    );
    await init();
    _syncSoLoudFilters();
  }

  double get _tuningFactor => _currentQuality == '432Hz' ? (432.0 / 440.0) : 1.0;

  double get _effectiveSpeed => (_currentSpeed * _tuningFactor).clamp(0.45, 1.55);

  void _syncSoLoudFilters() {
    if (kIsWeb || !SoLoud.instance.isInitialized) return;
    try {
      final filters = SoLoud.instance.filters;
      final eq = filters.parametricEqFilter;
      final reverb = filters.freeverbFilter;
      final limiter = filters.limiterFilter;

      // 1. 9-Band Graphic Equalizer (pure bypass when all bands are flat 0 dB)
      double maxBoostDb = 0.0;
      bool anyEqActive = false;
      for (final db in _manualEqBands) {
        if (db.abs() > 0.05) anyEqActive = true;
        if (db > maxBoostDb) maxBoostDb = db;
      }

      final preset = _environmentPresets[_currentPreset] ?? _environmentPresets['normal']!;
      final double rawWet = _currentPreset == 'normal'
          ? (_currentReverbMultiplier > 1.0
              ? ((_currentReverbMultiplier - 1.0) * 0.25).clamp(0.0, 0.42)
              : 0.0)
          : (preset.baseWet * _currentReverbMultiplier).clamp(0.0, 0.48);
      final bool reverbActive = rawWet > 0.002;
      final bool needLimiter = (anyEqActive && maxBoostDb > 0.05) || reverbActive;

      // 1. Anti-clipping protection limiter (activated first so EQ/Reverb sit upstream of it)
      if (needLimiter) {
        if (!limiter.isActive) {
          limiter.activate();
        }
        limiter.threshold.value = -1.0;
        limiter.outputCeiling.value = -0.5;
        limiter.releaseTime.value = 120.0;
        limiter.wet.value = 1.0;
      } else if (limiter.isActive) {
        limiter.deactivate();
      }

      // 2. 9-Band Graphic Equalizer (2048 STFT window + smooth Q=0.85 to prevent metallic ringing)
      if (anyEqActive) {
        if (!eq.isActive) {
          final limIdx = limiter.index;
          eq.activate(index: limIdx >= 0 ? limIdx : null);
          eq.numBands.value = 9.0;
          eq.stftWindowSize.value = 2048.0;
          eq.wet.value = 1.0;
        }
        for (int i = 0; i < 9; i++) {
          final db = _manualEqBands[i].clamp(-12.0, 12.0);
          final gainLin = math.pow(10.0, db / 20.0).toDouble().clamp(0.0, 4.0);
          eq.bandFreq(i).value = _eqBandHz[i];
          eq.bandQ(i).value = 0.85;
          eq.bandGain(i).value = gainLin;
        }
      } else if (eq.isActive) {
        eq.deactivate();
      }

      // 3. Environment Presets + Reverb Multiplier (Freeverb)
      if (reverbActive) {
        if (!reverb.isActive) {
          final limIdx = limiter.index;
          reverb.activate(index: limIdx >= 0 ? limIdx : null);
        }
        reverb.freeze.value = 0.0;
        reverb.roomSize.value = preset.roomSize;
        reverb.damp.value = preset.damp;
        reverb.width.value = preset.width;
        reverb.wet.value = rawWet;
      } else if (reverb.isActive) {
        reverb.deactivate();
      }

      // 4. Live Speed + 432Hz/440Hz Frequency Tuning
      final handle = _activeHandle;
      if (handle != null && SoLoud.instance.getIsValidVoiceHandle(handle)) {
        SoLoud.instance.setRelativePlaySpeed(handle, _effectiveSpeed);
      }
    } catch (e, st) {
      unawaited(recordCrashReport('[SYNC_FILTERS_ERROR]\n$e\n$st'));
    }
  }

  Future<void> setSleepTimer(int? minutes) async {
    _sleepTimer?.cancel();
    _sleepTimer = null;

    if (minutes != null && minutes > 0) {
      _sleepTimer = Timer(Duration(minutes: minutes), () {
        pause();
      });
    }
  }

  Future<bool> clearAudioCache() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final cleared = await _channel.invokeMethod<bool>('clearAudioCache');
        return cleared ?? false;
      } catch (_) {}
    }
    return true;
  }

  Future<AudioCacheStats> getAudioCacheStats() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final raw = await _channel.invokeMapMethod<String, dynamic>('getAudioCacheStats');
        if (raw != null) {
          final bytes = (raw['cacheBytes'] as num?)?.toInt() ?? 0;
          final files = (raw['cachedFiles'] as num?)?.toInt() ?? 0;
          return AudioCacheStats(cacheBytes: bytes, cachedFiles: files);
        }
      } catch (_) {}
    }
    return const AudioCacheStats(cacheBytes: 0, cachedFiles: 0);
  }

  Future<bool> hasAudioPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      if (await Permission.audio.isGranted) return true;
      if (await Permission.storage.isGranted) return true;
    } catch (_) {}
    return false;
  }

  Future<void> _ensureAndroidPermissions() {
    return _permissionFuture ??= _requestAndroidPermissionsSequential();
  }

  Future<void> _requestAndroidPermissionsSequential() async {
    try {
      var audioStatus = await Permission.audio.status;
      if (!audioStatus.isGranted) {
        audioStatus = await Permission.audio.request();
      }
      if (!audioStatus.isGranted) {
        final storageStatus = await Permission.storage.status;
        if (!storageStatus.isGranted) {
          await Permission.storage.request();
        }
      }
      final notifStatus = await Permission.notification.status;
      if (!notifStatus.isGranted) {
        await Permission.notification.request();
      }
    } catch (_) {
    } finally {
      _permissionFuture = null;
    }
  }

  static const int defaultFetchLimit = 50;

  Future<DeviceAudioPage> scanDeviceAudioPage({
    int limit = defaultFetchLimit,
    int offset = 0,
  }) async {
    await init();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _ensureAndroidPermissions();

        final raw = await _channel.invokeMethod<dynamic>(
          'scanDeviceAudio',
          {
            'limit': limit.clamp(1, defaultFetchLimit),
            'offset': offset < 0 ? 0 : offset,
          },
        );

        List<dynamic>? rawTracks;
        bool hasMore = false;
        if (raw is Map) {
          final inner = raw['tracks'];
          if (inner is List) rawTracks = inner;
          hasMore = raw['hasMore'] == true;
        } else if (raw is List) {
          rawTracks = raw;
        }

        if (rawTracks != null) {
          final tracks = rawTracks
              .whereType<Map>()
              .map(
                (item) => TrackEntity(
                  id: item['id']?.toString() ?? 'device-track',
                  title: item['title']?.toString() ?? 'Unknown Track',
                  artist: item['artist']?.toString() ?? '',
                  album: item['album']?.toString() ?? '',
                  duration: (item['duration'] as int?) ?? 180,
                  genre: 'Device',
                  isLocal: true,
                  localFilePath: item['uri']?.toString(),
                ),
              )
              .toList();
          return DeviceAudioPage(tracks: tracks, hasMore: hasMore);
        }
      } catch (_) {}
    }
    return const DeviceAudioPage(tracks: [], hasMore: false);
  }

  Future<List<TrackEntity>> scanDeviceAudio({
    int limit = defaultFetchLimit,
    int offset = 0,
  }) async {
    final page = await scanDeviceAudioPage(limit: limit, offset: offset);
    return page.tracks;
  }

  /// Cross-platform audio file picker (essential on iOS Files/iCloud, optional on Android).
  Future<List<TrackEntity>> importDeviceAudioFiles() async {
    await init();
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.audio,
      );
      if (files.isEmpty) return const [];

      final picked = <TrackEntity>[];
      for (final file in files) {
        final path = file.path;
        if (path == null || path.isEmpty) continue;
        final cleanTitle = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
        picked.add(
          TrackEntity(
            id: 'local-${path.hashCode.abs()}',
            title: cleanTitle.isNotEmpty ? cleanTitle : 'Local Track',
            artist: '',
            album: 'Imported',
            duration: 180,
            genre: 'Device',
            isLocal: true,
            localFilePath: path,
          ),
        );
      }
      return picked;
    } catch (_) {
      return const [];
    }
  }

  void _emitAndSyncSystemState({
    required int positionSeconds,
    required bool completed,
    bool forceSystemSync = false,
    bool stopped = false,
  }) {
    if (!_stateController.isClosed) {
      _stateController.add(
        AudioPlaybackState(
          isPlaying: _isPlaying,
          positionSeconds: positionSeconds,
          durationSeconds: _lastDurationSeconds,
          completed: completed,
        ),
      );
    }

    final now = DateTime.now();
    if (forceSystemSync ||
        _lastSyncedPlaying != _isPlaying ||
        now.difference(_lastSystemSyncAt).inMilliseconds >= 950) {
      _lastSystemSyncAt = now;
      _lastSyncedPlaying = _isPlaying;
      _audioHandler?.syncPlaybackState(
        isPlaying: _isPlaying,
        position: Duration(seconds: positionSeconds),
        speed: _effectiveSpeed,
        stopped: stopped,
      );
    }
  }

  void dispose() {
    _playRequestToken++;
    _sleepTimer?.cancel();
    _positionPollTimer?.cancel();
    _interruptionSub?.cancel();
    _becomingNoisySub?.cancel();
    _soundEventSub?.cancel();
    if (!kIsWeb && SoLoud.instance.isInitialized) {
      try {
        SoLoud.instance.deinit();
      } catch (_) {}
    }
    if (!_stateController.isClosed) {
      _stateController.close();
    }
    if (!_permissionController.isClosed) {
      _permissionController.close();
    }
  }
}

class _ViorikAudioHandler extends BaseAudioHandler with SeekHandler {
  final NativeAudioBridge _bridge;

  _ViorikAudioHandler(this._bridge);

  void updateCurrentMediaItem({
    required TrackEntity track,
    required int durationSeconds,
  }) {
    try {
      mediaItem.add(
        MediaItem(
          id: track.id,
          title: track.title,
          artist: track.artist.isNotEmpty ? track.artist : 'Viorik',
          album: track.album,
          duration: Duration(seconds: durationSeconds),
          artUri: _bridge.defaultArtworkUri,
        ),
      );
    } catch (_) {}
  }

  void syncPlaybackState({
    required bool isPlaying,
    required Duration position,
    required double speed,
    bool stopped = false,
  }) {
    try {
      playbackState.add(
        PlaybackState(
          controls: [
            MediaControl.skipToPrevious,
            isPlaying ? MediaControl.pause : MediaControl.play,
            MediaControl.skipToNext,
            MediaControl.stop,
          ],
          systemActions: const {
            MediaAction.seek,
            MediaAction.seekForward,
            MediaAction.seekBackward,
            MediaAction.stop,
          },
          androidCompactActionIndices: const [0, 1, 3],
          processingState:
              stopped ? AudioProcessingState.idle : AudioProcessingState.ready,
          playing: stopped ? false : isPlaying,
          updatePosition: position,
          speed: isPlaying ? speed : 0.0,
        ),
      );
    } catch (_) {}
  }

  @override
  Future<void> play() => _bridge.play();

  @override
  Future<void> pause() => _bridge.pause();

  @override
  Future<void> seek(Duration position) => _bridge.seekTo(position.inSeconds);

  @override
  Future<void> skipToNext() async => _bridge.onSkipNext?.call();

  @override
  Future<void> skipToPrevious() async => _bridge.onSkipPrevious?.call();

  @override
  Future<void> stop() => _bridge.stop(notifyUi: true);
}

class AudioCacheStats {
  final int cacheBytes;
  final int cachedFiles;

  const AudioCacheStats({
    required this.cacheBytes,
    required this.cachedFiles,
  });

  String get formattedSize {
    if (cacheBytes <= 0) return '0.0 MB';
    if (cacheBytes < 1024 * 1024) {
      final kb = (cacheBytes / 1024.0).clamp(1.0, 999.0);
      return '${kb.toStringAsFixed(0)} KB';
    }
    final mb = cacheBytes / (1024.0 * 1024.0);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class DeviceAudioPage {
  final List<TrackEntity> tracks;
  final bool hasMore;

  const DeviceAudioPage({
    required this.tracks,
    required this.hasMore,
  });
}

class AudioPlaybackState {
  final bool isPlaying;
  final int positionSeconds;
  final int durationSeconds;
  final bool completed;

  const AudioPlaybackState({
    required this.isPlaying,
    required this.positionSeconds,
    required this.durationSeconds,
    required this.completed,
  });
}
