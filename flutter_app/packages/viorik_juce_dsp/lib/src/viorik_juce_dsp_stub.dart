import 'dart:typed_data';

class ViorikJuceDsp {
  ViorikJuceDsp._();
  static final ViorikJuceDsp instance = ViorikJuceDsp._();

  bool get isNativeAvailable => false;
  bool get isJuceLinked => false;
  String get engineVersion => 'Dart Preview Stub';

  bool init({
    double sampleRate = 48000.0,
    int maxBlockSize = 2048,
    int numChannels = 2,
  }) =>
      false;

  bool loadAndPlay(String filePath, {double startPositionSeconds = 0.0}) => false;
  void play() {}
  void pause() {}
  void stop() {}
  void seek(double positionSeconds) {}

  bool getIsPlaying() => false;
  double getPositionSeconds() => 0.0;
  double getDurationSeconds() => 0.0;
  bool consumeCompleted() => false;

  void syncParameters({
    required int presetId,
    required double speedRate,
    required double tuningFactor,
    required double reverbMultiplier,
    required List<double> userBandsDb,
  }) {}

  List<double>? compute16MasterBandsDb() => null;
  double? getSafeInputGainDb() => null;

  double? computeSafeGain({
    required double activeRmsDbfs,
    required double samplePeakDbfs,
    double maxPositiveUserEqDb = 0.0,
  }) =>
      null;

  void processInterleavedFloat32(Float32List samples, int numChannels) {}
  void reset() {}
  void dispose() {}
}
