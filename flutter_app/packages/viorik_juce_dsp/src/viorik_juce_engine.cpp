#include "viorik_juce_engine.hpp"

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstring>
#include <memory>
#include <mutex>

#if defined(__ANDROID__)
  #include <jni.h>
#endif

#if defined(__has_include)
  #if __has_include(<juce_dsp/juce_dsp.h>) && \
      __has_include(<juce_audio_basics/juce_audio_basics.h>) && \
      __has_include(<juce_audio_devices/juce_audio_devices.h>) && \
      __has_include(<juce_audio_formats/juce_audio_formats.h>) && \
      __has_include(<juce_events/juce_events.h>)
    #define VIORIK_HAS_JUCE 1
    #ifndef JUCE_CORE_INCLUDE_JNI_HELPERS
      #define JUCE_CORE_INCLUDE_JNI_HELPERS 1
    #endif
    #include <juce_core/juce_core.h>
    #include <juce_events/juce_events.h>
    #include <juce_audio_basics/juce_audio_basics.h>
    #include <juce_audio_formats/juce_audio_formats.h>
    #include <juce_audio_devices/juce_audio_devices.h>
    #include <juce_dsp/juce_dsp.h>
  #else
    #define VIORIK_HAS_JUCE 0
  #endif
#else
  #define VIORIK_HAS_JUCE 0
#endif

namespace {

constexpr int kUserBandCount = 9;
constexpr int kMasterBandCount = 16;

constexpr std::array<double, kUserBandCount> kUserBandHz = {
    63.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0
};

constexpr std::array<double, kMasterBandCount> kMasterCutoffHz = {
    45.0, 70.0, 105.0, 160.0, 240.0, 360.0, 540.0, 800.0,
    1200.0, 1800.0, 2700.0, 4000.0, 6000.0, 9000.0, 13500.0, 20000.0
};

struct PresetDspConfig {
    double baseWet;
    double roomSize;
    double damping;
    double stereoWidth;
    double subDb;
    double boomCutDb;
    double mudCutDb;
    double midFocusDb;
    double glareSmoothDb;
    double airDb;
};

constexpr std::array<PresetDspConfig, 6> kPresets = {{
    // 0: normal (pure phase-coherent direct output, dry by default)
    {0.00, 0.25, 0.65, 1.00, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0},
    // 1: room
    {0.14, 0.42, 0.58, 1.06, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0},
    // 2: hall
    {0.21, 0.72, 0.45, 1.10, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0},
    // 3: stadium
    {0.27, 0.88, 0.35, 1.12, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0},
    // 4: plate
    {0.17, 0.58, 0.30, 1.08, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0},
    // 5: studio
    {0.09, 0.32, 0.70, 1.04, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0},
}};

inline double clampDouble(double v, double lo, double hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

inline double gaussianLogBump(double freqHz, double centerHz, double sigmaOctaves) {
    if (freqHz <= 0.0 || centerHz <= 0.0) return 0.0;
    const double octDist = std::log2(freqHz / centerHz);
    const double z = octDist / sigmaOctaves;
    return std::exp(-0.5 * z * z);
}

#if !VIORIK_HAS_JUCE
struct FallbackBiquad {
    double b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0;
    double z1[2] = {0.0, 0.0};
    double z2[2] = {0.0, 0.0};

    void configureHighPass(double sampleRate, double freqHz, double q) {
        const double sr = std::max(8000.0, sampleRate);
        const double w0 = 2.0 * 3.14159265358979323846 * freqHz / sr;
        const double cosw = std::cos(w0);
        const double sinw = std::sin(w0);
        const double alpha = sinw / (2.0 * std::max(0.1, q));
        const double a0 = 1.0 + alpha;
        b0 = ((1.0 + cosw) * 0.5) / a0;
        b1 = (-(1.0 + cosw)) / a0;
        b2 = ((1.0 + cosw) * 0.5) / a0;
        a1 = (-2.0 * cosw) / a0;
        a2 = (1.0 - alpha) / a0;
    }

    void reset() { z1[0] = z1[1] = z2[0] = z2[1] = 0.0; }

    float process(float in, int ch) {
        const double x = static_cast<double>(in);
        const double y = b0 * x + z1[ch];
        z1[ch] = b1 * x - a1 * y + z2[ch];
        z2[ch] = b2 * x - a2 * y;
        return static_cast<float>(y);
    }
};
#endif

struct EngineState {
    std::mutex controlMutex;
    std::mutex fallbackDspMutex;
    bool initialized = false;
    double sampleRate = 48000.0;
    int32_t maxBlockSize = 2048;
    int32_t numChannels = 2;

    // Lock-free atomic DSP state (zero audio-thread blocking or skipped blocks)
    std::atomic<int32_t> presetId{0};
    std::atomic<double> speedRate{1.0};
    std::atomic<double> tuningFactor{1.0};
    std::atomic<double> reverbMultiplier{1.0};
    std::atomic<double> trackNormGain{1.0};
    std::array<std::atomic<double>, kUserBandCount> userBandsDb;
    std::atomic<uint64_t> paramGeneration{1};
    std::atomic<uint64_t> appliedGeneration{0};

    std::atomic<bool> trackCompletedFlag{false};

    EngineState() {
        for (auto& b : userBandsDb) {
            b.store(0.0, std::memory_order_relaxed);
        }
    }

#if VIORIK_HAS_JUCE
    using IIRFilter = juce::dsp::ProcessorDuplicator<
        juce::dsp::IIR::Filter<float>,
        juce::dsp::IIR::Coefficients<float>>;

    struct ViorikDspPipeline {
        std::array<IIRFilter, kUserBandCount> userEqFilters;
        std::array<bool, kUserBandCount> userEqActive = {};

        juce::dsp::Reverb reverb;
        juce::dsp::Limiter<float> limiter;
        juce::dsp::Gain<float> inputTrim;

        double activeSampleRate = 48000.0;
        float activeStereoWidth = 1.0f;
        bool reverbEnabled = false;
        bool anyUserEqActive = false;
        bool inputTrimEnabled = false;

        void prepare(const juce::dsp::ProcessSpec& spec) {
            activeSampleRate = spec.sampleRate >= 8000.0 ? spec.sampleRate : 48000.0;
            for (auto& eq : userEqFilters) {
                eq.prepare(spec);
            }
            inputTrim.prepare(spec);
            reverb.prepare(spec);
            limiter.prepare(spec);
        }

        void reset() {
            for (auto& eq : userEqFilters) {
                eq.reset();
            }
            inputTrim.reset();
            reverb.reset();
            limiter.reset();
        }

        void processAudioBlock(juce::AudioBuffer<float>& buffer, int startSample, int numSamples) {
            if (numSamples <= 0 || buffer.getNumChannels() <= 0) return;

            const int chCount = std::min(buffer.getNumChannels(), 2);
            const bool stereoWidthActive = chCount == 2 && std::fabs(activeStereoWidth - 1.0f) > 0.001f;

            // Pure bit-exact JUCE engine bypass when no user EQ, width, or reverb is active
            if (!inputTrimEnabled && !anyUserEqActive && !stereoWidthActive && !reverbEnabled) {
                return;
            }

            std::array<float*, 2> chans = {nullptr, nullptr};
            for (int c = 0; c < chCount; ++c) {
                chans[static_cast<size_t>(c)] = buffer.getWritePointer(c, startSample);
            }

            juce::dsp::AudioBlock<float> block(
                chans.data(),
                static_cast<size_t>(chCount),
                static_cast<size_t>(numSamples));
            juce::dsp::ProcessContextReplacing<float> ctx(block);

            if (inputTrimEnabled) {
                inputTrim.process(ctx);
            }

            // 1. User 9-Band Graphic EQ (clean bypass on any flat 0 dB or above-Nyquist band)
            if (anyUserEqActive) {
                for (size_t i = 0; i < kUserBandCount; ++i) {
                    if (userEqActive[i]) {
                        userEqFilters[i].process(ctx);
                    }
                }
            }

            // 2. Linear phase-coherent Mid/Side stereo stage (only when preset width != 1.0)
            if (stereoWidthActive) {
                float* L = chans[0];
                float* R = chans[1];
                const float width = activeStereoWidth;
                for (int i = 0; i < numSamples; ++i) {
                    const float mid = 0.5f * (L[i] + R[i]);
                    const float side = 0.5f * (L[i] - R[i]) * width;
                    L[i] = mid + side;
                    R[i] = mid - side;
                }
            }

            // 3. Conditional Studio Reverb (completely bypassed when dry)
            if (reverbEnabled) {
                reverb.process(ctx);
            }

            // 4. Clipping protection limiter when user EQ boost or reverb is engaged
            limiter.process(ctx);
        }
    };

    /**
     * Single-stage audiophile playback + resampling + DSP source.
     * Uses bit-exact direct passthrough when source/device sampleRate & 1.0x/440Hz match,
     * and JUCE's -96 dB WindowedSincInterpolator whenever resampling or tuning/speed shifts occur.
     */
    struct ViorikCubicAudioSource : public juce::AudioSource {
        static constexpr int kScratchCapacity = 32768;
        static constexpr int kTempReadCapacity = 8192;

        EngineState& owner;
        std::unique_ptr<juce::AudioFormatReaderSource> readerSource;
        std::unique_ptr<juce::BufferingAudioSource> bufferingSource;
        std::array<juce::WindowedSincInterpolator, 2> interpolators;
        bool wasBypassingResampler = true;

        juce::AudioBuffer<float> inputScratch;
        juce::AudioBuffer<float> tempReadBuffer;
        int bufferedInputSamples = 0;

        double sourceSampleRate = 44100.0;
        double deviceSampleRate = 48000.0;
        bool sourceIsMono = false;
        juce::int64 totalSourceSamples = 0;
        juce::int64 nextSourceReadPos = 0;
        double fractionalSourcePos = 0.0;

        std::atomic<bool> playing{false};
        std::atomic<juce::int64> pendingSeekSample{-1};
        std::atomic<double> atomicPositionSec{0.0};
        std::atomic<double> atomicDurationSec{0.0};
        float currentFadeGain = 0.0f;

        explicit ViorikCubicAudioSource(EngineState& st) : owner(st) {
            inputScratch.setSize(2, kScratchCapacity);
            tempReadBuffer.setSize(2, kTempReadCapacity);
        }

        void prepareToPlay(int samplesPerBlockExpected, double sr) override {
            deviceSampleRate = sr >= 8000.0 ? sr : 48000.0;
            const int prepBlock = std::max(2048, samplesPerBlockExpected);
            if (bufferingSource) {
                bufferingSource->prepareToPlay(prepBlock, deviceSampleRate);
            }

            owner.sampleRate = deviceSampleRate;
            juce::dsp::ProcessSpec spec{
                deviceSampleRate,
                static_cast<juce::uint32>(prepBlock),
                2
            };
            owner.dspPipeline.prepare(spec);
            owner.applyParametersToPipeline();
            owner.dspPipeline.reset();
        }

        void releaseResources() override {
            if (bufferingSource) {
                bufferingSource->releaseResources();
            }
        }

        void resetStreamState(juce::int64 startSample) {
            bufferedInputSamples = 0;
            for (auto& interp : interpolators) {
                interp.reset();
            }
            nextSourceReadPos = std::max<juce::int64>(0, std::min(startSample, totalSourceSamples));
            fractionalSourcePos = static_cast<double>(nextSourceReadPos);
            atomicPositionSec.store(
                sourceSampleRate > 0.0 ? fractionalSourcePos / sourceSampleRate : 0.0,
                std::memory_order_release);
            if (bufferingSource) {
                bufferingSource->setNextReadPosition(nextSourceReadPos);
            }
        }

        void loadSourcePrepared(
            std::unique_ptr<juce::AudioFormatReaderSource> newReader,
            std::unique_ptr<juce::BufferingAudioSource> newBuffering,
            std::unique_ptr<juce::AudioFormatReaderSource>& oldReaderOut,
            std::unique_ptr<juce::BufferingAudioSource>& oldBufferingOut,
            double srcSampleRate,
            int srcChannels,
            juce::int64 totalSamples,
            double startSeconds) {
            playing.store(false, std::memory_order_release);
            pendingSeekSample.store(-1, std::memory_order_release);
            currentFadeGain = 0.0f;

            oldBufferingOut = std::move(bufferingSource);
            oldReaderOut = std::move(readerSource);
            bufferingSource = std::move(newBuffering);
            readerSource = std::move(newReader);

            sourceSampleRate = srcSampleRate > 0.0 ? srcSampleRate : 44100.0;
            sourceIsMono = srcChannels <= 1;
            totalSourceSamples = std::max<juce::int64>(0, totalSamples);
            const double lenSec = sourceSampleRate > 0.0
                ? static_cast<double>(totalSourceSamples) / sourceSampleRate
                : 0.0;
            atomicDurationSec.store(lenSec, std::memory_order_release);

            const juce::int64 startSample = totalSourceSamples > 0
                ? static_cast<juce::int64>(clampDouble(startSeconds, 0.0, std::max(0.0, lenSec - 0.1)) * sourceSampleRate)
                : 0;
            resetStreamState(startSample);

            owner.dspPipeline.reset();
            owner.applyParametersToPipeline();
        }

        void unload() {
            playing.store(false, std::memory_order_release);
            pendingSeekSample.store(-1, std::memory_order_release);
            currentFadeGain = 0.0f;
            if (bufferingSource) {
                bufferingSource->releaseResources();
                bufferingSource.reset();
            }
            readerSource.reset();
            totalSourceSamples = 0;
            bufferedInputSamples = 0;
            atomicPositionSec.store(0.0, std::memory_order_release);
            atomicDurationSec.store(0.0, std::memory_order_release);
        }

        void getNextAudioBlock(const juce::AudioSourceChannelInfo& info) override {
            if (info.buffer == nullptr || info.numSamples <= 0) return;

            info.clearActiveBufferRegion();

            const uint64_t latestGen = owner.paramGeneration.load(std::memory_order_acquire);
            if (latestGen != owner.appliedGeneration.load(std::memory_order_acquire)) {
                owner.applyParametersToPipeline();
            }

            if (!bufferingSource || totalSourceSamples <= 0) {
                currentFadeGain = 0.0f;
                return;
            }

            const juce::int64 seekReq = pendingSeekSample.exchange(-1, std::memory_order_acq_rel);
            if (seekReq >= 0) {
                resetStreamState(seekReq);
                owner.dspPipeline.reset();
                currentFadeGain = 0.0f;
            }

            const bool isPlay = playing.load(std::memory_order_acquire);
            if (!isPlay && currentFadeGain <= 0.0001f) {
                return;
            }

            const int outChannels = std::min(2, info.buffer->getNumChannels());
            if (outChannels <= 0) return;

            int offset = 0;
            while (offset < info.numSamples) {
                const int numOut = std::min(1024, info.numSamples - offset);
                const int startSample = info.startSample + offset;

                const double srRatio = sourceSampleRate / std::max(8000.0, deviceSampleRate);
                const double speed = owner.speedRate.load(std::memory_order_relaxed);
                const double tuning = owner.tuningFactor.load(std::memory_order_relaxed);
                const double effectiveRatio = clampDouble(srRatio * speed * tuning, 0.25, 3.0);

                const int neededInput = std::min(
                    kScratchCapacity - 32,
                    static_cast<int>(std::ceil(numOut * effectiveRatio)) + 64);

                while (bufferedInputSamples < neededInput && nextSourceReadPos < totalSourceSamples) {
                    const int space = kScratchCapacity - bufferedInputSamples;
                    const int chunk = static_cast<int>(std::min<juce::int64>(
                        std::min(space, kTempReadCapacity),
                        totalSourceSamples - nextSourceReadPos));
                    if (chunk <= 0) break;

                    tempReadBuffer.clear(0, chunk);
                    juce::AudioSourceChannelInfo readInfo(&tempReadBuffer, 0, chunk);
                    bufferingSource->getNextAudioBlock(readInfo);

                    // Duplicate mono channel 0 cleanly to stereo R so mono files never play single-ear
                    const float* ch0 = tempReadBuffer.getReadPointer(0);
                    const float* ch1 = sourceIsMono ? ch0 : tempReadBuffer.getReadPointer(1);
                    inputScratch.copyFrom(0, bufferedInputSamples, ch0, chunk);
                    inputScratch.copyFrom(1, bufferedInputSamples, ch1, chunk);

                    bufferedInputSamples += chunk;
                    nextSourceReadPos += chunk;
                }

                // Pad silence at end-of-file so interpolator finishes tail cleanly
                if (bufferedInputSamples < neededInput) {
                    const int padCount = neededInput - bufferedInputSamples;
                    inputScratch.clear(bufferedInputSamples, padCount);
                    bufferedInputSamples += padCount;
                }

                const bool bitExactBypass = std::fabs(effectiveRatio - 1.0) < 1e-4;
                int consumed = 0;

                if (bitExactBypass) {
                    const int toCopy = std::min(numOut, bufferedInputSamples);
                    for (int ch = 0; ch < outChannels; ++ch) {
                        info.buffer->copyFrom(
                            ch,
                            startSample,
                            inputScratch.getReadPointer(ch),
                            toCopy);
                    }
                    consumed = toCopy;
                    wasBypassingResampler = true;
                } else {
                    if (wasBypassingResampler) {
                        for (auto& interp : interpolators) {
                            interp.reset();
                        }
                        wasBypassingResampler = false;
                    }
                    for (int ch = 0; ch < outChannels; ++ch) {
                        const float* srcPtr = inputScratch.getReadPointer(ch);
                        float* dstPtr = info.buffer->getWritePointer(ch, startSample);
                        consumed = interpolators[static_cast<size_t>(ch)].process(
                            effectiveRatio,
                            srcPtr,
                            dstPtr,
                            numOut);
                    }
                }

                consumed = std::max(0, std::min(consumed, bufferedInputSamples));
                const int remaining = bufferedInputSamples - consumed;
                if (remaining > 0 && consumed > 0) {
                    for (int ch = 0; ch < 2; ++ch) {
                        float* buf = inputScratch.getWritePointer(ch);
                        std::memmove(buf, buf + consumed, static_cast<size_t>(remaining) * sizeof(float));
                    }
                }
                bufferedInputSamples = remaining;

                // Smooth 5ms micro-ramp to eliminate start/pause/seek clicks
                const float targetFade = isPlay ? 1.0f : 0.0f;
                if (std::fabs(currentFadeGain - targetFade) > 0.0001f) {
                    const float step = 1.0f / 240.0f;
                    for (int i = 0; i < numOut; ++i) {
                        if (currentFadeGain < targetFade) {
                            currentFadeGain = std::min(targetFade, currentFadeGain + step);
                        } else {
                            currentFadeGain = std::max(targetFade, currentFadeGain - step);
                        }
                        for (int ch = 0; ch < outChannels; ++ch) {
                            float* ptr = info.buffer->getWritePointer(ch, startSample);
                            ptr[i] *= currentFadeGain;
                        }
                    }
                }

                // Process unified lock-free JUCE DSP mastering chain on EVERY chunk (always <= 1024 <= maxBlockSize)
                owner.dspPipeline.processAudioBlock(*info.buffer, startSample, numOut);

                if (isPlay) {
                    fractionalSourcePos += static_cast<double>(numOut) * effectiveRatio;
                    const double maxPos = static_cast<double>(totalSourceSamples);
                    if (fractionalSourcePos >= maxPos && nextSourceReadPos >= totalSourceSamples) {
                        fractionalSourcePos = maxPos;
                        atomicPositionSec.store(
                            sourceSampleRate > 0.0 ? maxPos / sourceSampleRate : 0.0,
                            std::memory_order_release);
                        playing.store(false, std::memory_order_release);
                        owner.trackCompletedFlag.store(true, std::memory_order_release);
                        break;
                    } else {
                        atomicPositionSec.store(
                            sourceSampleRate > 0.0 ? fractionalSourcePos / sourceSampleRate : 0.0,
                            std::memory_order_release);
                    }
                }

                offset += numOut;
            }
        }
    };

    std::unique_ptr<juce::TimeSliceThread> readAheadThread;
    juce::AudioFormatManager formatManager;
    std::unique_ptr<ViorikCubicAudioSource> cubicSource;
    juce::AudioSourcePlayer sourcePlayer;
    std::unique_ptr<juce::AudioDeviceManager> deviceManager;
    ViorikDspPipeline dspPipeline;
    juce::AudioBuffer<float> offlineScratch;
#else
    FallbackBiquad hp1;
    FallbackBiquad hp2;
#endif

    double interpolateUserEqDb(double freqHz) const {
        if (freqHz <= kUserBandHz.front()) {
            return userBandsDb.front().load(std::memory_order_relaxed);
        }
        if (freqHz >= kUserBandHz.back()) {
            return userBandsDb.back().load(std::memory_order_relaxed);
        }
        const double logTarget = std::log2(freqHz);
        for (size_t i = 0; i < kUserBandCount - 1; ++i) {
            const double f0 = kUserBandHz[i];
            const double f1 = kUserBandHz[i + 1];
            if (freqHz >= f0 && freqHz <= f1) {
                const double l0 = std::log2(f0);
                const double l1 = std::log2(f1);
                const double t = (logTarget - l0) / std::max(1e-6, l1 - l0);
                const double v0 = userBandsDb[i].load(std::memory_order_relaxed);
                const double v1 = userBandsDb[i + 1].load(std::memory_order_relaxed);
                return v0 + (v1 - v0) * t;
            }
        }
        return 0.0;
    }

    const PresetDspConfig& activePreset() const {
        const int32_t pid = presetId.load(std::memory_order_relaxed);
        const size_t idx = (pid >= 0 && pid < static_cast<int32_t>(kPresets.size()))
            ? static_cast<size_t>(pid)
            : 0;
        return kPresets[idx];
    }

    double computeContourDb(double /*freqHz*/) const {
        return 0.0;
    }

    double computeSafeHeadroomDb() const {
        double maxUserBoost = 0.0;
        for (const auto& b : userBandsDb) {
            const double val = b.load(std::memory_order_relaxed);
            if (val > maxUserBoost) maxUserBoost = val;
        }
        return maxUserBoost > 0.05 ? clampDouble(-maxUserBoost * 0.5, -6.0, 0.0) : 0.0;
    }

    void applyParametersToPipeline() {
        const auto& cfg = activePreset();
        const double sr = std::max(8000.0, sampleRate);
        const double safeGainDb = computeSafeHeadroomDb();
        const uint64_t targetGen = paramGeneration.load(std::memory_order_acquire);

#if VIORIK_HAS_JUCE
        const double dspSr = dspPipeline.activeSampleRate >= 8000.0 ? dspPipeline.activeSampleRate : sr;
        const float maxSafeHz = static_cast<float>(dspSr * 0.41);

        // 1. Update all 9 User Graphic EQ bands safely below Nyquist
        bool anyEq = false;
        for (size_t i = 0; i < kUserBandCount; ++i) {
            const double db = clampDouble(userBandsDb[i].load(std::memory_order_relaxed), -12.0, 12.0);
            const bool safeFreq = kUserBandHz[i] < dspSr * 0.43;
            const bool active = safeFreq && std::fabs(db) > 0.05;
            dspPipeline.userEqActive[i] = active;
            if (active) anyEq = true;
            const float gainLin = juce::Decibels::decibelsToGain(static_cast<float>(db));
            const float hz = std::min(static_cast<float>(kUserBandHz[i]), maxSafeHz);
            if (i == 0) {
                *dspPipeline.userEqFilters[i].state =
                    juce::dsp::IIR::ArrayCoefficients<float>::makeLowShelf(dspSr, hz, 0.707f, gainLin);
            } else if (i == kUserBandCount - 1) {
                *dspPipeline.userEqFilters[i].state =
                    juce::dsp::IIR::ArrayCoefficients<float>::makeHighShelf(dspSr, hz, 0.707f, gainLin);
            } else {
                *dspPipeline.userEqFilters[i].state =
                    juce::dsp::IIR::ArrayCoefficients<float>::makePeakFilter(dspSr, hz, 1.15f, gainLin);
            }
        }
        dspPipeline.anyUserEqActive = anyEq;

        dspPipeline.inputTrimEnabled = std::fabs(safeGainDb) > 0.05;
        dspPipeline.inputTrim.setGainDecibels(static_cast<float>(safeGainDb));
        dspPipeline.activeStereoWidth = static_cast<float>(cfg.stereoWidth);

        const int32_t pid = presetId.load(std::memory_order_relaxed);
        const double revMult = reverbMultiplier.load(std::memory_order_relaxed);
        const double rawWet = (pid == 0)
            ? (revMult > 1.0 ? clampDouble((revMult - 1.0) * 0.25, 0.0, 0.42) : 0.0)
            : clampDouble(cfg.baseWet * revMult, 0.0, 0.48);

        dspPipeline.reverbEnabled = rawWet > 0.002;
        if (dspPipeline.reverbEnabled) {
            juce::dsp::Reverb::Parameters rp;
            rp.roomSize = static_cast<float>(cfg.roomSize);
            rp.damping = static_cast<float>(cfg.damping);
            rp.wetLevel = static_cast<float>(rawWet * 0.65);
            rp.dryLevel = static_cast<float>(std::max(0.80, 1.0 - rawWet * 0.18));
            rp.width = 0.92f;
            rp.freezeMode = 0.0f;
            dspPipeline.reverb.setParameters(rp);
        }

        dspPipeline.limiter.setThreshold(-0.5f);
        dspPipeline.limiter.setRelease(120.0f);
#else
        hp1.configureHighPass(sr, 28.0, 0.5412);
        hp2.configureHighPass(sr, 28.0, 1.3066);
        (void)cfg;
        (void)safeGainDb;
#endif
        appliedGeneration.store(targetGen, std::memory_order_release);
    }

};

EngineState& engine() {
    static EngineState instance;
    return instance;
}

} // namespace

#if VIORIK_HAS_JUCE && defined(__ANDROID__)
extern "C" JNIEXPORT void JNICALL
Java_com_viorik_app_MainActivity_nativeInitialiseJuce(
    JNIEnv* env,
    jobject /*thiz*/,
    jobject appContext) {
    if (!env || !appContext) return;
    static std::once_flag initOnce;
    std::call_once(initOnce, [env, appContext]() {
        juce::JNIClassBase::initialiseAllClasses(env, appContext);
        if (env->ExceptionCheck()) {
            env->ExceptionClear();
        }
        jobject localCtx = env->NewLocalRef(appContext);
        juce::Thread::initialiseJUCE(env, localCtx ? localCtx : appContext);
        if (env->ExceptionCheck()) {
            env->ExceptionClear();
        }
        if (localCtx) {
            env->DeleteLocalRef(localCtx);
        }
        juce::MessageManager::getInstance();
    });
}
#endif

extern "C" {

VIORIK_EXPORT int32_t viorik_juce_init(double sampleRate, int32_t maxBlockSize, int32_t numChannels) {
    auto& st = engine();
    std::lock_guard<std::mutex> lock(st.controlMutex);

    st.sampleRate = sampleRate >= 8000.0 ? sampleRate : 48000.0;
    st.maxBlockSize = maxBlockSize > 0 ? std::min(maxBlockSize, 16384) : 2048;
    st.numChannels = (numChannels == 1 || numChannels == 2) ? numChannels : 2;

#if VIORIK_HAS_JUCE
    if (!st.initialized) {
        juce::MessageManager::getInstance();

        st.formatManager.registerBasicFormats();
        st.readAheadThread = std::make_unique<juce::TimeSliceThread>("ViorikAudioIO");
        st.readAheadThread->startThread(juce::Thread::Priority::high);

        st.cubicSource = std::make_unique<EngineState::ViorikCubicAudioSource>(st);
        st.sourcePlayer.setSource(st.cubicSource.get());

        st.deviceManager = std::make_unique<juce::AudioDeviceManager>();
        const auto err = st.deviceManager->initialiseWithDefaultDevices(0, 2);
        if (err.isEmpty()) {
            if (auto* dev = st.deviceManager->getCurrentAudioDevice()) {
                const double devSr = dev->getCurrentSampleRate();
                if (devSr >= 8000.0) {
                    st.sampleRate = devSr;
                }
            }
        }
        st.offlineScratch.setSize(st.numChannels, st.maxBlockSize, false, true, true);

        juce::dsp::ProcessSpec spec{
            st.sampleRate,
            static_cast<juce::uint32>(std::max<int32_t>(2048, st.maxBlockSize)),
            2
        };
        st.dspPipeline.prepare(spec);
        st.applyParametersToPipeline();
        st.dspPipeline.reset();
        st.initialized = true;

        if (err.isEmpty()) {
            st.deviceManager->addAudioCallback(&st.sourcePlayer);
        }
    } else {
        if (st.deviceManager) {
            const juce::ScopedLock sl(st.deviceManager->getAudioCallbackLock());
            juce::dsp::ProcessSpec spec{
                st.sampleRate,
                static_cast<juce::uint32>(std::max<int32_t>(2048, st.maxBlockSize)),
                2
            };
            st.dspPipeline.prepare(spec);
            st.applyParametersToPipeline();
            st.dspPipeline.reset();
        }
    }
#else
    st.hp1.reset();
    st.hp2.reset();
    st.applyParametersToPipeline();
    st.initialized = true;
#endif

    return 1;
}

VIORIK_EXPORT int32_t viorik_juce_load_and_play(const char* utf8FilePath, double startPositionSeconds) {
    if (!utf8FilePath || utf8FilePath[0] == '\0') return 0;

    auto& st = engine();
    std::lock_guard<std::mutex> lock(st.controlMutex);
    if (!st.initialized) {
        return 0;
    }

#if VIORIK_HAS_JUCE
    if (!st.deviceManager || !st.cubicSource || !st.readAheadThread) {
        return 0;
    }

    if (st.deviceManager->getCurrentAudioDevice() == nullptr) {
        const auto err = st.deviceManager->initialiseWithDefaultDevices(0, 2);
        if (err.isEmpty() && st.deviceManager->getCurrentAudioDevice() != nullptr) {
            st.deviceManager->addAudioCallback(&st.sourcePlayer);
        } else {
            return 0;
        }
    }

    st.trackCompletedFlag.store(false, std::memory_order_release);

    const juce::File audioFile(juce::String::fromUTF8(utf8FilePath));
    if (!audioFile.existsAsFile()) {
        return 0;
    }

    std::unique_ptr<juce::AudioFormatReader> reader(st.formatManager.createReaderFor(audioFile));
    if (!reader || reader->numChannels == 0) {
        return 0;
    }

    st.trackNormGain.store(1.0, std::memory_order_relaxed);
    st.paramGeneration.fetch_add(1, std::memory_order_release);

    const double sourceSampleRate = reader->sampleRate > 0.0 ? reader->sampleRate : 44100.0;
    const int sourceChannels = static_cast<int>(reader->numChannels);
    const juce::int64 totalSamples = reader->lengthInSamples;

    auto newReaderSource = std::make_unique<juce::AudioFormatReaderSource>(reader.release(), true);
    auto newBufferingSource = std::make_unique<juce::BufferingAudioSource>(
        newReaderSource.get(),
        *st.readAheadThread,
        false,
        65536,
        2,
        false);

    const double devSr = st.cubicSource->deviceSampleRate >= 8000.0
        ? st.cubicSource->deviceSampleRate
        : st.sampleRate;
    const int prepBlock = std::max(2048, st.maxBlockSize);
    newBufferingSource->prepareToPlay(prepBlock, devSr);

    std::unique_ptr<juce::AudioFormatReaderSource> oldReader;
    std::unique_ptr<juce::BufferingAudioSource> oldBuffering;
    {
        const juce::ScopedLock sl(st.deviceManager->getAudioCallbackLock());
        st.cubicSource->loadSourcePrepared(
            std::move(newReaderSource),
            std::move(newBufferingSource),
            oldReader,
            oldBuffering,
            sourceSampleRate,
            sourceChannels,
            totalSamples,
            startPositionSeconds);
        st.cubicSource->playing.store(true, std::memory_order_release);
    }

    if (oldBuffering) {
        oldBuffering->releaseResources();
        oldBuffering.reset();
    }
    oldReader.reset();
    return 1;
#else
    (void)startPositionSeconds;
    return 0;
#endif
}

VIORIK_EXPORT void viorik_juce_play(void) {
#if VIORIK_HAS_JUCE
    auto& st = engine();
    if (st.cubicSource) {
        st.trackCompletedFlag.store(false, std::memory_order_release);
        st.cubicSource->playing.store(true, std::memory_order_release);
    }
#endif
}

VIORIK_EXPORT void viorik_juce_pause(void) {
#if VIORIK_HAS_JUCE
    auto& st = engine();
    if (st.cubicSource) {
        st.cubicSource->playing.store(false, std::memory_order_release);
    }
#endif
}

VIORIK_EXPORT void viorik_juce_stop(void) {
#if VIORIK_HAS_JUCE
    auto& st = engine();
    st.trackCompletedFlag.store(false, std::memory_order_release);
    if (st.cubicSource) {
        st.cubicSource->playing.store(false, std::memory_order_release);
        st.cubicSource->pendingSeekSample.store(0, std::memory_order_release);
        st.cubicSource->atomicPositionSec.store(0.0, std::memory_order_release);
    }
#endif
}

VIORIK_EXPORT void viorik_juce_seek(double positionSeconds) {
#if VIORIK_HAS_JUCE
    auto& st = engine();
    if (st.cubicSource) {
        const double dur = st.cubicSource->atomicDurationSec.load(std::memory_order_acquire);
        if (dur > 0.0) {
            st.trackCompletedFlag.store(false, std::memory_order_release);
            const double clampedSec = clampDouble(positionSeconds, 0.0, dur);
            const juce::int64 targetSample = static_cast<juce::int64>(
                clampedSec * st.cubicSource->sourceSampleRate);
            st.cubicSource->pendingSeekSample.store(targetSample, std::memory_order_release);
            st.cubicSource->atomicPositionSec.store(clampedSec, std::memory_order_release);
        }
    }
#else
    (void)positionSeconds;
#endif
}

VIORIK_EXPORT int32_t viorik_juce_get_is_playing(void) {
#if VIORIK_HAS_JUCE
    auto& st = engine();
    return (st.cubicSource && st.cubicSource->playing.load(std::memory_order_acquire)) ? 1 : 0;
#else
    return 0;
#endif
}

VIORIK_EXPORT double viorik_juce_get_position_seconds(void) {
#if VIORIK_HAS_JUCE
    auto& st = engine();
    return st.cubicSource
        ? std::max(0.0, st.cubicSource->atomicPositionSec.load(std::memory_order_acquire))
        : 0.0;
#else
    return 0.0;
#endif
}

VIORIK_EXPORT double viorik_juce_get_duration_seconds(void) {
#if VIORIK_HAS_JUCE
    auto& st = engine();
    return st.cubicSource
        ? std::max(0.0, st.cubicSource->atomicDurationSec.load(std::memory_order_acquire))
        : 0.0;
#else
    return 0.0;
#endif
}

VIORIK_EXPORT int32_t viorik_juce_consume_completed(void) {
    auto& st = engine();
    return st.trackCompletedFlag.exchange(false, std::memory_order_acq_rel) ? 1 : 0;
}

VIORIK_EXPORT int32_t viorik_juce_is_juce_linked(void) {
    return VIORIK_HAS_JUCE;
}

VIORIK_EXPORT const char* viorik_juce_version(void) {
#if VIORIK_HAS_JUCE
    return "JUCE 8.0.17 · Cubic Resampler + Oboe/CoreAudio + DSP";
#else
    return "Viorik C++ DSP Fallback";
#endif
}

VIORIK_EXPORT void viorik_juce_set_preset_and_tuning(
    int32_t presetId,
    double speedRate,
    double tuningFactor,
    double reverbMultiplier) {
    auto& st = engine();
    st.presetId.store(presetId, std::memory_order_relaxed);
    st.speedRate.store(clampDouble(speedRate, 0.45, 1.55), std::memory_order_relaxed);
    st.tuningFactor.store(clampDouble(tuningFactor, 0.85, 1.15), std::memory_order_relaxed);
    st.reverbMultiplier.store(clampDouble(reverbMultiplier, 0.0, 2.0), std::memory_order_relaxed);
    st.paramGeneration.fetch_add(1, std::memory_order_release);
}

VIORIK_EXPORT void viorik_juce_set_user_band(int32_t bandIndex, double gainDb) {
    if (bandIndex < 0 || bandIndex >= kUserBandCount) return;
    auto& st = engine();
    st.userBandsDb[static_cast<size_t>(bandIndex)].store(
        clampDouble(gainDb, -12.0, 12.0),
        std::memory_order_relaxed);
    st.paramGeneration.fetch_add(1, std::memory_order_release);
}

VIORIK_EXPORT double viorik_juce_get_master_band_db(int32_t bandIndex) {
    if (bandIndex < 0 || bandIndex >= kMasterBandCount) return 0.0;
    auto& st = engine();

    const double prevHz = bandIndex == 0 ? 22.0 : kMasterCutoffHz[static_cast<size_t>(bandIndex - 1)];
    const double centerHz = std::sqrt(prevHz * kMasterCutoffHz[static_cast<size_t>(bandIndex)]);
    const auto& cfg = st.activePreset();

    const int32_t pid = st.presetId.load(std::memory_order_relaxed);
    const double revMult = st.reverbMultiplier.load(std::memory_order_relaxed);
    const double ambiencePresenceDb = pid == 0
        ? 0.0
        : clampDouble(cfg.baseWet * revMult * 4.5, 0.0, 2.2);
    const double spatialShaping = ambiencePresenceDb * gaussianLogBump(centerHz, 7500.0, 0.95);

    const double total = st.interpolateUserEqDb(centerHz)
        + st.computeContourDb(centerHz)
        + spatialShaping;
    return clampDouble(total, -12.0, 12.0);
}

VIORIK_EXPORT double viorik_juce_get_safe_input_gain_db(void) {
    return engine().computeSafeHeadroomDb();
}

VIORIK_EXPORT double viorik_juce_compute_safe_gain(
    double activeRmsDbfs,
    double samplePeakDbfs,
    double maxPositiveUserEqDb) {
    const double safeRms = std::isfinite(activeRmsDbfs) ? activeRmsDbfs : -14.1;
    const double safePeak = std::isfinite(samplePeakDbfs) ? samplePeakDbfs : -1.0;
    const double eqPadDb = std::max(0.0, maxPositiveUserEqDb) * 0.85;
    const double estimatedInputLufs = safeRms + 0.7;
    const double targetLufs = -14.1;
    const double peakCeilingDbfs = -3.3 - eqPadDb;

    const double gNorm = std::pow(10.0, (targetLufs - estimatedInputLufs) / 20.0);
    const double gPeak = std::pow(10.0, (peakCeilingDbfs - safePeak) / 20.0);
    return clampDouble(std::min(gNorm, gPeak), 0.35, 1.35);
}

VIORIK_EXPORT void viorik_juce_process_interleaved(
    float* interleavedPcm,
    int32_t numFrames,
    int32_t numChannels) {
    if (!interleavedPcm || numFrames <= 0 || (numChannels != 1 && numChannels != 2)) return;

    auto& st = engine();
    std::lock_guard<std::mutex> lock(st.fallbackDspMutex);
    if (!st.initialized) {
        st.sampleRate = 48000.0;
        st.maxBlockSize = std::max(numFrames, 2048);
        st.numChannels = numChannels;
        st.initialized = true;
    }

    if (st.paramGeneration.load(std::memory_order_acquire) != st.appliedGeneration.load(std::memory_order_acquire)) {
        st.applyParametersToPipeline();
    }

#if VIORIK_HAS_JUCE
    const int32_t maxBlock = std::max<int32_t>(1, st.offlineScratch.getNumSamples());
    int32_t offset = 0;
    while (offset < numFrames) {
        const int32_t chunk = std::min(maxBlock, numFrames - offset);
        for (int ch = 0; ch < numChannels; ++ch) {
            float* dst = st.offlineScratch.getWritePointer(ch);
            for (int32_t i = 0; i < chunk; ++i) {
                dst[i] = interleavedPcm[(offset + i) * numChannels + ch];
            }
        }
        st.dspPipeline.processAudioBlock(st.offlineScratch, 0, chunk);
        for (int ch = 0; ch < numChannels; ++ch) {
            const float* src = st.offlineScratch.getReadPointer(ch);
            for (int32_t i = 0; i < chunk; ++i) {
                interleavedPcm[(offset + i) * numChannels + ch] = src[i];
            }
        }
        offset += chunk;
    }
#else
    const double safeHeadroomDb = st.computeSafeHeadroomDb();
    const int32_t pid = st.presetId.load(std::memory_order_relaxed);
    const double revMult = st.reverbMultiplier.load(std::memory_order_relaxed);
    const bool normalDirectBypass =
        pid == 0 && std::fabs(safeHeadroomDb) <= 0.05 && revMult <= 1.0;
    if (normalDirectBypass) {
        return;
    }
    const double trimLin = std::pow(10.0, safeHeadroomDb / 20.0);
    const double ceilingLin = 0.9441;
    for (int32_t i = 0; i < numFrames; ++i) {
        for (int ch = 0; ch < numChannels; ++ch) {
            float s = static_cast<float>(interleavedPcm[i * numChannels + ch] * trimLin);
            const double absS = std::fabs(static_cast<double>(s));
            if (absS > ceilingLin) {
                s = static_cast<float>(std::copysign(ceilingLin * std::tanh(absS / ceilingLin), s));
            }
            interleavedPcm[i * numChannels + ch] = s;
        }
    }
#endif
}

VIORIK_EXPORT void viorik_juce_reset(void) {
    auto& st = engine();
#if VIORIK_HAS_JUCE
    if (st.deviceManager) {
        const juce::ScopedLock sl(st.deviceManager->getAudioCallbackLock());
        st.dspPipeline.reset();
    } else {
        st.dspPipeline.reset();
    }
#else
    std::lock_guard<std::mutex> lock(st.fallbackDspMutex);
    st.hp1.reset();
    st.hp2.reset();
#endif
}

VIORIK_EXPORT void viorik_juce_destroy(void) {
    auto& st = engine();
    std::lock_guard<std::mutex> lock(st.controlMutex);
#if VIORIK_HAS_JUCE
    st.trackCompletedFlag.store(false, std::memory_order_release);
    if (st.deviceManager) {
        {
            const juce::ScopedLock sl(st.deviceManager->getAudioCallbackLock());
            if (st.cubicSource) {
                st.cubicSource->unload();
            }
        }
        st.deviceManager->removeAudioCallback(&st.sourcePlayer);
        st.deviceManager->closeAudioDevice();
        st.deviceManager.reset();
    }
    st.sourcePlayer.setSource(nullptr);
    st.cubicSource.reset();
    if (st.readAheadThread) {
        st.readAheadThread->stopThread(1000);
        st.readAheadThread.reset();
    }
#endif
    st.initialized = false;
}

} // extern "C"
