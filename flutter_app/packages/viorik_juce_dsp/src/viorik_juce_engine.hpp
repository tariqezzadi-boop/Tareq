#pragma once

#include <stdint.h>

#if defined(_WIN32)
  #define VIORIK_EXPORT __declspec(dllexport)
#else
  #define VIORIK_EXPORT __attribute__((visibility("default"))) __attribute__((used))
#endif

#ifdef __cplusplus
extern "C" {
#endif

/// Preset IDs matching Dart EqualizerPreset order:
/// 0=normal, 1=room, 2=hall, 3=stadium, 4=plate, 5=studio
VIORIK_EXPORT int32_t viorik_juce_init(double sampleRate, int32_t maxBlockSize, int32_t numChannels);
VIORIK_EXPORT int32_t viorik_juce_is_juce_linked(void);
VIORIK_EXPORT const char* viorik_juce_version(void);

/// Full JUCE 8 playback & transport API (AudioFormatManager + AudioTransportSource + Oboe/CoreAudio)
VIORIK_EXPORT int32_t viorik_juce_load_and_play(const char* utf8FilePath, double startPositionSeconds);
VIORIK_EXPORT void viorik_juce_play(void);
VIORIK_EXPORT void viorik_juce_pause(void);
VIORIK_EXPORT void viorik_juce_stop(void);
VIORIK_EXPORT void viorik_juce_seek(double positionSeconds);

VIORIK_EXPORT int32_t viorik_juce_get_is_playing(void);
VIORIK_EXPORT double viorik_juce_get_position_seconds(void);
VIORIK_EXPORT double viorik_juce_get_duration_seconds(void);
VIORIK_EXPORT int32_t viorik_juce_consume_completed(void);

VIORIK_EXPORT void viorik_juce_set_preset_and_tuning(
    int32_t presetId,
    double speedRate,
    double tuningFactor,
    double reverbMultiplier);

VIORIK_EXPORT void viorik_juce_set_user_band(int32_t bandIndex, double gainDb);

VIORIK_EXPORT double viorik_juce_get_master_band_db(int32_t bandIndex);
VIORIK_EXPORT double viorik_juce_get_safe_input_gain_db(void);
VIORIK_EXPORT double viorik_juce_compute_safe_gain(
    double activeRmsDbfs,
    double samplePeakDbfs,
    double maxPositiveUserEqDb);

/// Processes interleaved stereo float32 PCM audio in-place using the JUCE 8 DSP chain.
VIORIK_EXPORT void viorik_juce_process_interleaved(
    float* interleavedPcm,
    int32_t numFrames,
    int32_t numChannels);

VIORIK_EXPORT void viorik_juce_reset(void);
VIORIK_EXPORT void viorik_juce_destroy(void);

#ifdef __cplusplus
}
#endif
