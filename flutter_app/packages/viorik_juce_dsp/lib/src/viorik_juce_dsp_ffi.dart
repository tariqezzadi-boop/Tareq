import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

typedef _InitNative = Int32 Function(Double sampleRate, Int32 maxBlockSize, Int32 numChannels);
typedef _InitDart = int Function(double sampleRate, int maxBlockSize, int numChannels);

typedef _LoadAndPlayNative = Int32 Function(Pointer<Utf8> utf8Path, Double startPositionSeconds);
typedef _LoadAndPlayDart = int Function(Pointer<Utf8> utf8Path, double startPositionSeconds);

typedef _VoidNative = Void Function();
typedef _VoidDart = void Function();

typedef _SeekNative = Void Function(Double positionSeconds);
typedef _SeekDart = void Function(double positionSeconds);

typedef _IntZeroNative = Int32 Function();
typedef _IntZeroDart = int Function();

typedef _DoubleZeroNative = Double Function();
typedef _DoubleZeroDart = double Function();

typedef _VersionNative = Pointer<Utf8> Function();
typedef _VersionDart = Pointer<Utf8> Function();

typedef _SetPresetTuningNative = Void Function(
  Int32 presetId,
  Double speedRate,
  Double tuningFactor,
  Double reverbMultiplier,
);
typedef _SetPresetTuningDart = void Function(
  int presetId,
  double speedRate,
  double tuningFactor,
  double reverbMultiplier,
);

typedef _SetUserBandNative = Void Function(Int32 bandIndex, Double gainDb);
typedef _SetUserBandDart = void Function(int bandIndex, double gainDb);

typedef _GetMasterBandNative = Double Function(Int32 bandIndex);
typedef _GetMasterBandDart = double Function(int bandIndex);

typedef _ComputeSafeGainNative = Double Function(
  Double activeRmsDbfs,
  Double samplePeakDbfs,
  Double maxPositiveUserEqDb,
);
typedef _ComputeSafeGainDart = double Function(
  double activeRmsDbfs,
  double samplePeakDbfs,
  double maxPositiveUserEqDb,
);

typedef _ProcessInterleavedNative = Void Function(
  Pointer<Float> pcm,
  Int32 numFrames,
  Int32 numChannels,
);
typedef _ProcessInterleavedDart = void Function(
  Pointer<Float> pcm,
  int numFrames,
  int numChannels,
);

class ViorikJuceDsp {
  ViorikJuceDsp._();
  static final ViorikJuceDsp instance = ViorikJuceDsp._();

  bool _loaded = false;
  bool _loadAttempted = false;
  bool _juceLinked = false;
  String _version = 'JUCE 8 C++ Engine';

  _InitDart? _initFn;
  _LoadAndPlayDart? _loadAndPlayFn;
  _VoidDart? _playFn;
  _VoidDart? _pauseFn;
  _VoidDart? _stopFn;
  _SeekDart? _seekFn;
  _IntZeroDart? _isPlayingFn;
  _DoubleZeroDart? _getPositionFn;
  _DoubleZeroDart? _getDurationFn;
  _IntZeroDart? _consumeCompletedFn;
  _IntZeroDart? _isLinkedFn;
  _VersionDart? _versionFn;
  _SetPresetTuningDart? _setPresetTuningFn;
  _SetUserBandDart? _setUserBandFn;
  _GetMasterBandDart? _getMasterBandFn;
  _DoubleZeroDart? _getSafeInputGainFn;
  _ComputeSafeGainDart? _computeSafeGainFn;
  _ProcessInterleavedDart? _processInterleavedFn;
  _VoidDart? _resetFn;
  _VoidDart? _destroyFn;

  bool get isNativeAvailable => _loaded;
  bool get isJuceLinked => _juceLinked;
  String get engineVersion => _version;

  void _ensureLoaded() {
    if (_loadAttempted) return;
    _loadAttempted = true;
    try {
      final DynamicLibrary lib;
      if (Platform.isAndroid) {
        lib = DynamicLibrary.open('libviorik_juce_dsp.so');
      } else if (Platform.isIOS || Platform.isMacOS) {
        lib = DynamicLibrary.process();
      } else {
        return;
      }

      _initFn = lib.lookupFunction<_InitNative, _InitDart>('viorik_juce_init');
      _loadAndPlayFn = lib.lookupFunction<_LoadAndPlayNative, _LoadAndPlayDart>(
        'viorik_juce_load_and_play',
      );
      _playFn = lib.lookupFunction<_VoidNative, _VoidDart>('viorik_juce_play');
      _pauseFn = lib.lookupFunction<_VoidNative, _VoidDart>('viorik_juce_pause');
      _stopFn = lib.lookupFunction<_VoidNative, _VoidDart>('viorik_juce_stop');
      _seekFn = lib.lookupFunction<_SeekNative, _SeekDart>('viorik_juce_seek');
      _isPlayingFn = lib.lookupFunction<_IntZeroNative, _IntZeroDart>(
        'viorik_juce_get_is_playing',
      );
      _getPositionFn = lib.lookupFunction<_DoubleZeroNative, _DoubleZeroDart>(
        'viorik_juce_get_position_seconds',
      );
      _getDurationFn = lib.lookupFunction<_DoubleZeroNative, _DoubleZeroDart>(
        'viorik_juce_get_duration_seconds',
      );
      _consumeCompletedFn = lib.lookupFunction<_IntZeroNative, _IntZeroDart>(
        'viorik_juce_consume_completed',
      );
      _isLinkedFn = lib.lookupFunction<_IntZeroNative, _IntZeroDart>(
        'viorik_juce_is_juce_linked',
      );
      _versionFn = lib.lookupFunction<_VersionNative, _VersionDart>('viorik_juce_version');
      _setPresetTuningFn =
          lib.lookupFunction<_SetPresetTuningNative, _SetPresetTuningDart>(
        'viorik_juce_set_preset_and_tuning',
      );
      _setUserBandFn = lib.lookupFunction<_SetUserBandNative, _SetUserBandDart>(
        'viorik_juce_set_user_band',
      );
      _getMasterBandFn =
          lib.lookupFunction<_GetMasterBandNative, _GetMasterBandDart>(
        'viorik_juce_get_master_band_db',
      );
      _getSafeInputGainFn =
          lib.lookupFunction<_DoubleZeroNative, _DoubleZeroDart>(
        'viorik_juce_get_safe_input_gain_db',
      );
      _computeSafeGainFn =
          lib.lookupFunction<_ComputeSafeGainNative, _ComputeSafeGainDart>(
        'viorik_juce_compute_safe_gain',
      );
      _processInterleavedFn =
          lib.lookupFunction<_ProcessInterleavedNative, _ProcessInterleavedDart>(
        'viorik_juce_process_interleaved',
      );
      _resetFn = lib.lookupFunction<_VoidNative, _VoidDart>('viorik_juce_reset');
      _destroyFn = lib.lookupFunction<_VoidNative, _VoidDart>('viorik_juce_destroy');

      _juceLinked = (_isLinkedFn?.call() ?? 0) == 1;
      final ptr = _versionFn?.call();
      if (ptr != null && ptr.address != 0) {
        _version = ptr.toDartString();
      }
      _loaded = true;
    } catch (_) {
      _loaded = false;
    }
  }

  bool init({
    double sampleRate = 48000.0,
    int maxBlockSize = 2048,
    int numChannels = 2,
  }) {
    _ensureLoaded();
    if (!_loaded || _initFn == null) return false;
    try {
      return _initFn!(sampleRate, maxBlockSize, numChannels) == 1;
    } catch (_) {
      return false;
    }
  }

  bool loadAndPlay(String filePath, {double startPositionSeconds = 0.0}) {
    if (!_loaded || _loadAndPlayFn == null || filePath.isEmpty) return false;
    final Pointer<Utf8> pathPtr = filePath.toNativeUtf8(allocator: calloc);
    try {
      return _loadAndPlayFn!(pathPtr, startPositionSeconds) == 1;
    } catch (_) {
      return false;
    } finally {
      calloc.free(pathPtr);
    }
  }

  void play() {
    if (!_loaded) return;
    try {
      _playFn?.call();
    } catch (_) {}
  }

  void pause() {
    if (!_loaded) return;
    try {
      _pauseFn?.call();
    } catch (_) {}
  }

  void stop() {
    if (!_loaded) return;
    try {
      _stopFn?.call();
    } catch (_) {}
  }

  void seek(double positionSeconds) {
    if (!_loaded) return;
    try {
      _seekFn?.call(positionSeconds);
    } catch (_) {}
  }

  bool getIsPlaying() {
    if (!_loaded || _isPlayingFn == null) return false;
    try {
      return _isPlayingFn!() == 1;
    } catch (_) {
      return false;
    }
  }

  double getPositionSeconds() {
    if (!_loaded || _getPositionFn == null) return 0.0;
    try {
      return _getPositionFn!();
    } catch (_) {
      return 0.0;
    }
  }

  double getDurationSeconds() {
    if (!_loaded || _getDurationFn == null) return 0.0;
    try {
      return _getDurationFn!();
    } catch (_) {
      return 0.0;
    }
  }

  bool consumeCompleted() {
    if (!_loaded || _consumeCompletedFn == null) return false;
    try {
      return _consumeCompletedFn!() == 1;
    } catch (_) {
      return false;
    }
  }

  void syncParameters({
    required int presetId,
    required double speedRate,
    required double tuningFactor,
    required double reverbMultiplier,
    required List<double> userBandsDb,
  }) {
    if (!_loaded) return;
    try {
      _setPresetTuningFn?.call(presetId, speedRate, tuningFactor, reverbMultiplier);
      if (_setUserBandFn != null) {
        final count = userBandsDb.length < 9 ? userBandsDb.length : 9;
        for (int i = 0; i < count; i++) {
          _setUserBandFn!(i, userBandsDb[i]);
        }
      }
    } catch (_) {}
  }

  List<double>? compute16MasterBandsDb() {
    if (!_loaded || _getMasterBandFn == null) return null;
    try {
      return List<double>.generate(16, (i) => _getMasterBandFn!(i));
    } catch (_) {
      return null;
    }
  }

  double? getSafeInputGainDb() {
    if (!_loaded || _getSafeInputGainFn == null) return null;
    try {
      return _getSafeInputGainFn!();
    } catch (_) {
      return null;
    }
  }

  double? computeSafeGain({
    required double activeRmsDbfs,
    required double samplePeakDbfs,
    double maxPositiveUserEqDb = 0.0,
  }) {
    if (!_loaded || _computeSafeGainFn == null) return null;
    try {
      return _computeSafeGainFn!(activeRmsDbfs, samplePeakDbfs, maxPositiveUserEqDb);
    } catch (_) {
      return null;
    }
  }

  void processInterleavedFloat32(Float32List samples, int numChannels) {
    if (!_loaded || _processInterleavedFn == null || samples.isEmpty) return;
    final Pointer<Float> ptr = calloc<Float>(samples.length);
    try {
      ptr.asTypedList(samples.length).setAll(0, samples);
      _processInterleavedFn!(ptr, samples.length ~/ numChannels, numChannels);
      samples.setAll(0, ptr.asTypedList(samples.length));
    } catch (_) {
    } finally {
      calloc.free(ptr);
    }
  }

  void reset() {
    if (!_loaded) return;
    try {
      _resetFn?.call();
    } catch (_) {}
  }

  void dispose() {
    if (!_loaded) return;
    try {
      _destroyFn?.call();
    } catch (_) {}
  }
}
