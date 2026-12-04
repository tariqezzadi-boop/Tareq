#import "ViorikJuceDspPlugin.h"
#include "../../src/viorik_juce_engine.cpp"

// Force Xcode Release dead-strip to keep all dart:ffi C symbols alive inside Runner
__attribute__((used)) static const void* kViorikJuceExportTable[] = {
    (const void*)&viorik_juce_init,
    (const void*)&viorik_juce_is_juce_linked,
    (const void*)&viorik_juce_version,
    (const void*)&viorik_juce_load_and_play,
    (const void*)&viorik_juce_play,
    (const void*)&viorik_juce_pause,
    (const void*)&viorik_juce_stop,
    (const void*)&viorik_juce_seek,
    (const void*)&viorik_juce_get_is_playing,
    (const void*)&viorik_juce_get_position_seconds,
    (const void*)&viorik_juce_get_duration_seconds,
    (const void*)&viorik_juce_consume_completed,
    (const void*)&viorik_juce_set_preset_and_tuning,
    (const void*)&viorik_juce_set_user_band,
    (const void*)&viorik_juce_get_master_band_db,
    (const void*)&viorik_juce_get_safe_input_gain_db,
    (const void*)&viorik_juce_compute_safe_gain,
    (const void*)&viorik_juce_process_interleaved,
    (const void*)&viorik_juce_reset,
    (const void*)&viorik_juce_destroy,
};

@implementation ViorikJuceDspPlugin
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
    (void)registrar;
    volatile const void* anchor = kViorikJuceExportTable[0];
    (void)anchor;
}
@end
