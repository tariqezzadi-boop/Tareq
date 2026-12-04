import 'dart:async';
import 'dart:ui' show Color;
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:viorik_juce_dsp/viorik_juce_dsp.dart';
import '../../domain/entities/track_entity.dart';
import 'notification_artwork.dart'
    if (dart.library.io) 'notification_artwork_io.dart';

/// Unified Cross-Platform Audio Engine (Android & iOS) powered by:
/// - `viorik_juce_dsp` (JUCE 8.0.17-security via `dart:ffi`):
///   Oboe (Android) / CoreAudio (iOS) output, `AudioFormatManager` + `BufferingAudioSource`
///   disk streaming, `-96 dB WindowedSincInterpolator` cubic resampler for live speed +
///   432Hz/440Hz tuning, 9-band IIR graphic EQ, phase-coherent Mid/Side stereo stage,
///   studio `juce::dsp::Reverb`, and `juce::dsp::Limiter` clipping guard.
/// - `audio_service` (Android media notification, lockscreen & iOS Control Center)
/// - `audio_session` (Audio focus, interruptions & headphone unplug handling)
/// - `file_picker` (Cross-platform local audio import)
class NativeAudioBridge {
  NativeAudioBridge._internal();
  static final NativeAudioBridge instance = NativeAudioBridge._internal();

  static const MethodChannel _channel = MethodChannel('com.viorik.app/audio_engine');
  static const EventChannel _events = EventChannel('com.viorik.app/audio_events');

  /// Must match `kPresets` order in `viorik_juce_engine.cpp`:
  /// 0=normal, 1=room, 2=hall, 3=stadium, 4=plate, 5=studio
  static const Map<String, int> _presetIds = {
    'normal': 0,
    'room': 1,
    'hall': 2,
    'stadium': 3,
    'plate': 4,
    'studio': 5,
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
  Timer? _positionPollTimer;
  Timer? _sleepTimer;

  Future<void>? _initFuture;
  Future<void>? _permissionFuture;
  int _playRequestToken = 0;
  bool _initialized = false;
  bool _juceInitialized = false;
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

      // 2. Boot JUCE 8 Engine (Oboe on Android, CoreAudio on iOS)
      if (!kIsWeb) {
        await _trace('init:juce8');
        try {
          _initJuceSafely();
          _syncJuceParameters();
        } catch (e, st) {
          await recordCrashReport('[INIT:JUCE8]\n$e\n$st');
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
        (_) => _pollJuceTransportState(),
      );

      _initialized = true;
      await _trace('ok');
    } finally {
      _initFuture = null;
    }
  }

  void _initJuceSafely() {
    if (_juceInitialized) return;
    final ok = ViorikJuceDsp.instance.init(
      sampleRate: 48000.0,
      maxBlockSize: 2048,
      numChannels: 2,
    );
    _juceInitialized = ok;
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

  void _pollJuceTransportState() {
    if (kIsWeb || !_hasLoadedSource || !_juceInitialized) return;

    if (ViorikJuceDsp.instance.consumeCompleted()) {
      if (!_manualStopOrPause) {
        _emitTrackCompleted();
      }
      return;
    }

    final playingNow = ViorikJuceDsp.instance.getIsPlaying();
    final detectedDur = ViorikJuceDsp.instance.getDurationSeconds().round();
    if (detectedDur > 0 && detectedDur != _lastDurationSeconds) {
      _lastDurationSeconds = detectedDur;
    }
    final posSec = ViorikJuceDsp.instance
        .getPositionSeconds()
        .floor()
        .clamp(0, _lastDurationSeconds);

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
      if (!kIsWeb && _juceInitialized) {
        ViorikJuceDsp.instance.stop();
      }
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

      if (!_juceInitialized) {
        await _trace('playTrack:juceInit');
        _initJuceSafely();
      }
      if (requestToken != _playRequestToken) return;

      if (!_juceInitialized) {
        throw StateError(
          'JUCE 8 engine unavailable (${ViorikJuceDsp.instance.engineVersion})',
        );
      }

      await _trace('playTrack:syncFilters');
      _syncJuceParameters();

      final dotIdx = playablePath.lastIndexOf('.');
      final extTag = (dotIdx >= 0 && dotIdx < playablePath.length - 1)
          ? playablePath.substring(dotIdx + 1).toLowerCase()
          : 'unknown';
      await _trace('playTrack:juceLoad:$extTag');

      final loaded = ViorikJuceDsp.instance.loadAndPlay(
        playablePath,
        startPositionSeconds: 0.0,
      );
      if (requestToken != _playRequestToken) return;

      if (!loaded) {
        throw StateError('JUCE 8 failed to open audio source: $playablePath');
      }

      final detectedDurationSec = ViorikJuceDsp.instance.getDurationSeconds().round();
      if (detectedDurationSec > 0) {
        _lastDurationSeconds = detectedDurationSec;
      }

      _hasLoadedSource = true;
      _manualStopOrPause = false;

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
    if (_hasLoadedSource && _juceInitialized) {
      try {
        final session = await AudioSession.instance;
        await session.setActive(true);
      } catch (_) {}

      if (_completionEmittedForTrack) {
        ViorikJuceDsp.instance.seek(0.0);
        _lastPositionSeconds = 0;
      }
      _completionEmittedForTrack = false;
      _manualStopOrPause = false;
      _syncJuceParameters();
      ViorikJuceDsp.instance.play();
      _isPlaying = true;
      _emitAndSyncSystemState(
        positionSeconds: _lastPositionSeconds,
        completed: false,
        forceSystemSync: true,
      );
      return;
    }

    if (_currentTrack != null) {
      await playTrack(_currentTrack!);
    }
  }

  Future<void> pause() async {
    _manualStopOrPause = true;
    if (!kIsWeb && _juceInitialized) {
      ViorikJuceDsp.instance.pause();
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
    if (!kIsWeb && _juceInitialized) {
      ViorikJuceDsp.instance.stop();
    }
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

    if (!kIsWeb && _hasLoadedSource && _juceInitialized) {
      ViorikJuceDsp.instance.seek(clamped.toDouble());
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
    _syncJuceParameters();
    _emitAndSyncSystemState(
      positionSeconds: _lastPositionSeconds,
      completed: false,
    );
  }

  Future<void> setEqualizerAndReverb(String preset, double reverbMultiplier) async {
    _currentPreset = preset.toLowerCase();
    _currentReverbMultiplier = reverbMultiplier.clamp(0.0, 2.0);
    await init();
    _syncJuceParameters();
  }

  Future<void> setManualEqualizer(List<double> bandsDb) async {
    _manualEqBands = List<double>.generate(
      9,
      (i) => i < bandsDb.length ? bandsDb[i].clamp(-12.0, 12.0) : 0.0,
    );
    await init();
    _syncJuceParameters();
  }

  double get _tuningFactor => _currentQuality == '432Hz' ? (432.0 / 440.0) : 1.0;

  double get _effectiveSpeed => (_currentSpeed * _tuningFactor).clamp(0.45, 1.55);

  void _syncJuceParameters() {
    if (kIsWeb || !_juceInitialized) return;
    try {
      final presetId = _presetIds[_currentPreset] ?? 0;
      ViorikJuceDsp.instance.syncParameters(
        presetId: presetId,
        speedRate: _currentSpeed,
        tuningFactor: _tuningFactor,
        reverbMultiplier: _currentReverbMultiplier,
        userBandsDb: _manualEqBands,
      );
    } catch (e, st) {
      unawaited(recordCrashReport('[SYNC_JUCE_PARAMS_ERROR]\n$e\n$st'));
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
    if (!kIsWeb && _juceInitialized) {
      ViorikJuceDsp.instance.dispose();
      _juceInitialized = false;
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
