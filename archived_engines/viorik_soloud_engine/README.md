# Archived SoLoud 5.5.0 Engine (`viorik_soloud_engine`)

This folder holds the isolated `flutter_soloud` (`^5.5.0`) implementation of `NativeAudioBridge` (`native_audio_bridge_soloud.dart`) archived when Viorik switched to the **JUCE 8 (`8.0.17-security`)** native C++/FFI engine (`flutter_app/packages/viorik_juce_dsp`).

## To Restore SoLoud (if ever needed)
1. In `flutter_app/pubspec.yaml`, replace `viorik_juce_dsp` with `flutter_soloud: ^5.5.0`.
2. Copy `native_audio_bridge_soloud.dart` back to `flutter_app/lib/core/audio/native_audio_bridge.dart`.
3. Remove the `nativeInitialiseJuce` call from `MainActivity.kt`.
