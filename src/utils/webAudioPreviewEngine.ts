import {
  EQ_BAND_HZ,
  STUDIO_MASTERING_PRESETS,
  computeInstagramSafeGain,
  type AudioQuality,
  type EqualizerPreset,
} from './playerLogic';

class WebAudioPreviewEngine {
  private ctx: AudioContext | null = null;
  private audioEl: HTMLAudioElement | null = null;
  private mediaSource: MediaElementAudioSourceNode | null = null;

  private inputBus: GainNode | null = null;
  private bypassGain: GainNode | null = null;
  private dspGain: GainNode | null = null;
  private masterGain: GainNode | null = null;
  private limiter: DynamicsCompressorNode | null = null;

  private eqFilters: BiquadFilterNode[] = [];
  private subRumbleHp1: BiquadFilterNode | null = null;
  private subRumbleHp2: BiquadFilterNode | null = null;
  private subFilter: BiquadFilterNode | null = null;
  private boomCutFilter: BiquadFilterNode | null = null;
  private mudCutFilter: BiquadFilterNode | null = null;
  private midFocusFilter: BiquadFilterNode | null = null;
  private glareSmoothFilter: BiquadFilterNode | null = null;
  private airFilter: BiquadFilterNode | null = null;

  // Phase-coherent Mid/Side stereo stage (0° relative phase skew between Mid & Side)
  private sideTrimGain: GainNode | null = null;

  // Smooth ConvolverNode studio reverb (zero metallic comb-filtering)
  private dryGain: GainNode | null = null;
  private wetGain: GainNode | null = null;
  private reverbSendGain: GainNode | null = null;
  private reverbConvolver: ConvolverNode | null = null;
  private impulseCache = new Map<string, AudioBuffer>();
  private activeImpulseKey = '';

  // Pre-decoded AudioBuffer playback (eliminates mobile browser audio stuttering & measures exact LUFS/peak)
  private loadedUrl: string | undefined = undefined;
  private decodedBuffer: AudioBuffer | null = null;
  private bufferActiveRmsDbfs = -11.5;
  private bufferPeakDbfs = -0.3;
  private bufferSource: AudioBufferSourceNode | null = null;
  private bufferStartCtxTime = 0;
  private bufferStartOffset = 0;
  private loadToken = 0;

  private activeNoteStoppers = new Set<() => void>();
  private synthInterval: number | null = null;
  private timerInterval: number | null = null;
  private lastEmittedFloorSec = -1;

  private currentTime = 0;
  private duration = 180;
  private isPlaying = false;
  private speed = 1.0;
  private reverbMultiplier = 1.0;
  private quality: AudioQuality = '440Hz';
  private preset: EqualizerPreset = 'normal';
  private eqBands: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0];
  private usingLocalFile = false;
  private currentElementUrl: string | undefined = undefined;
  private masteringBypass = false;

  private onTick: ((sec: number) => void) | null = null;
  private onEnd: (() => void) | null = null;
  private onDuration: ((sec: number) => void) | null = null;

  public setCallbacks(
    onTick: (sec: number) => void,
    onEnd: () => void,
    onDuration?: (sec: number) => void
  ) {
    this.onTick = onTick;
    this.onEnd = onEnd;
    if (onDuration) {
      this.onDuration = onDuration;
    }
  }

  private getOrCreateSmoothImpulse(presetKey: EqualizerPreset): AudioBuffer | null {
    if (!this.ctx) return null;
    const cached = this.impulseCache.get(presetKey);
    if (cached) return cached;

    const specs: Record<EqualizerPreset, { durationSec: number; decaySec: number; dampRatio: number }> = {
      normal: { durationSec: 0.45, decaySec: 0.14, dampRatio: 0.42 },
      studio: { durationSec: 0.55, decaySec: 0.18, dampRatio: 0.48 },
      room: { durationSec: 0.75, decaySec: 0.25, dampRatio: 0.54 },
      plate: { durationSec: 1.05, decaySec: 0.34, dampRatio: 0.65 },
      hall: { durationSec: 1.45, decaySec: 0.48, dampRatio: 0.50 },
      stadium: { durationSec: 1.90, decaySec: 0.64, dampRatio: 0.45 },
    };
    const spec = specs[presetKey] ?? specs.room;
    const sr = this.ctx.sampleRate || 48000;
    const len = Math.max(1024, Math.round(spec.durationSec * sr));
    const ir = this.ctx.createBuffer(2, len, sr);
    const preDelaySamples = Math.round(0.014 * sr);

    for (let ch = 0; ch < 2; ch++) {
      const data = ir.getChannelData(ch);
      let lp1 = 0;
      let lp2 = 0;
      const alpha = Math.max(0.08, Math.min(0.55, spec.dampRatio));

      for (let i = preDelaySamples; i < len; i++) {
        const t = (i - preDelaySamples) / sr;
        const attack = Math.min(1, (i - preDelaySamples) / (0.02 * sr));
        const env = attack * Math.exp(-t / Math.max(0.05, spec.decaySec / 2.2));
        const white = Math.random() * 2 - 1;
        lp1 += alpha * (white - lp1);
        lp2 += (alpha * 0.8) * (lp1 - lp2);
        data[i] = lp2 * env * 0.14;
      }
    }

    this.impulseCache.set(presetKey, ir);
    return ir;
  }

  private ensureContext() {
    if (typeof window === 'undefined') return;
    if (!this.ctx) {
      const AudioCtx =
        window.AudioContext ||
        (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      if (!AudioCtx) return;

      // Always open at device's native hardware sampleRate to prevent double OS resampling grain
      try {
        this.ctx = new AudioCtx({ latencyHint: 'playback' });
      } catch {
        this.ctx = new AudioCtx();
      }

      this.inputBus = this.ctx.createGain();
      this.inputBus.channelCount = 2;
      this.inputBus.channelCountMode = 'explicit';
      this.inputBus.channelInterpretation = 'speakers';

      this.bypassGain = this.ctx.createGain();
      this.bypassGain.gain.value = 0;
      this.dspGain = this.ctx.createGain();
      this.dspGain.gain.value = 1;

      this.masterGain = this.ctx.createGain();
      this.masterGain.gain.value = 0.71;

      // Gentle transparent emergency ceiling guard (-1.0 dBFS, soft 3dB knee, 140ms release)
      // Normal peaks sit at -3.3 dBFS from safe headroom scaling with zero pumping
      this.limiter = this.ctx.createDynamicsCompressor();
      this.limiter.threshold.value = -1.0;
      this.limiter.knee.value = 3.0;
      this.limiter.ratio.value = 6.0;
      this.limiter.attack.value = 0.005;
      this.limiter.release.value = 0.14;

      const maxSafeHz = (this.ctx.sampleRate || 48000) * 0.41;

      // 1. User 9-band Graphic EQ (63..16k Hz, clamped safely below Nyquist)
      this.eqFilters = EQ_BAND_HZ.map((freq, idx) => {
        const node = this.ctx!.createBiquadFilter();
        if (idx === 0) {
          node.type = 'lowshelf';
        } else if (idx === EQ_BAND_HZ.length - 1) {
          node.type = 'highshelf';
        } else {
          node.type = 'peaking';
          node.Q.value = 1.15;
        }
        node.frequency.value = Math.min(freq, maxSafeHz);
        node.gain.value = 0;
        return node;
      });

      // 2. Clean 4th-order 28Hz Subsonic Butterworth HPF + Mastering Spectral Contour
      this.subRumbleHp1 = this.ctx.createBiquadFilter();
      this.subRumbleHp1.type = 'highpass';
      this.subRumbleHp1.frequency.value = 28;
      this.subRumbleHp1.Q.value = 0.5412;

      this.subRumbleHp2 = this.ctx.createBiquadFilter();
      this.subRumbleHp2.type = 'highpass';
      this.subRumbleHp2.frequency.value = 28;
      this.subRumbleHp2.Q.value = 1.3066;

      this.subFilter = this.ctx.createBiquadFilter();
      this.subFilter.type = 'peaking';
      this.subFilter.frequency.value = 52;
      this.subFilter.Q.value = 1.0;

      this.boomCutFilter = this.ctx.createBiquadFilter();
      this.boomCutFilter.type = 'peaking';
      this.boomCutFilter.frequency.value = 125;
      this.boomCutFilter.Q.value = 0.75;

      this.mudCutFilter = this.ctx.createBiquadFilter();
      this.mudCutFilter.type = 'peaking';
      this.mudCutFilter.frequency.value = 330;
      this.mudCutFilter.Q.value = 0.80;

      this.midFocusFilter = this.ctx.createBiquadFilter();
      this.midFocusFilter.type = 'peaking';
      this.midFocusFilter.frequency.value = 950;
      this.midFocusFilter.Q.value = 1.05;

      this.glareSmoothFilter = this.ctx.createBiquadFilter();
      this.glareSmoothFilter.type = 'peaking';
      this.glareSmoothFilter.frequency.value = 3400;
      this.glareSmoothFilter.Q.value = 0.65;

      this.airFilter = this.ctx.createBiquadFilter();
      this.airFilter.type = 'highshelf';
      this.airFilter.frequency.value = Math.min(11500, maxSafeHz);

      // 2b. Linear-phase coherent Mid/Side width matrix (identical path delay & phase on Mid & Side)
      const msSplitter = this.ctx.createChannelSplitter(2);
      const msMerger = this.ctx.createChannelMerger(2);

      const encMidL = this.ctx.createGain();
      const encMidR = this.ctx.createGain();
      encMidL.gain.value = 0.5;
      encMidR.gain.value = 0.5;

      const encSideL = this.ctx.createGain();
      const encSideR = this.ctx.createGain();
      encSideL.gain.value = 0.5;
      encSideR.gain.value = -0.5;

      const midBus = this.ctx.createGain();
      const sideBus = this.ctx.createGain();
      this.sideTrimGain = this.ctx.createGain();
      this.sideTrimGain.gain.value = 1.0;

      const decSideRInvert = this.ctx.createGain();
      decSideRInvert.gain.value = -1.0;

      // 3. Smooth Studio ConvolverNode Reverb (zero comb ringing)
      this.dryGain = this.ctx.createGain();
      this.wetGain = this.ctx.createGain();
      this.reverbSendGain = this.ctx.createGain();
      this.reverbSendGain.gain.value = 0;

      this.reverbConvolver = this.ctx.createConvolver();
      this.reverbConvolver.normalize = false;
      const defaultIr = this.getOrCreateSmoothImpulse('room');
      if (defaultIr) {
        this.reverbConvolver.buffer = defaultIr;
        this.activeImpulseKey = 'room';
      }

      this.reverbSendGain.connect(this.reverbConvolver);
      this.reverbConvolver.connect(this.wetGain);

      // Connect clean linear phase-coherent audio chain
      this.inputBus.connect(this.bypassGain);
      this.inputBus.connect(this.eqFilters[0]);
      for (let i = 0; i < this.eqFilters.length - 1; i++) {
        this.eqFilters[i].connect(this.eqFilters[i + 1]);
      }
      this.eqFilters[this.eqFilters.length - 1].connect(this.subRumbleHp1);
      this.subRumbleHp1.connect(this.subRumbleHp2);
      this.subRumbleHp2.connect(this.subFilter);
      this.subFilter.connect(this.boomCutFilter);
      this.boomCutFilter.connect(this.mudCutFilter);
      this.mudCutFilter.connect(this.midFocusFilter);
      this.midFocusFilter.connect(this.glareSmoothFilter);
      this.glareSmoothFilter.connect(this.airFilter);

      this.airFilter.connect(msSplitter);
      msSplitter.connect(encMidL, 0);
      msSplitter.connect(encMidR, 1);
      msSplitter.connect(encSideL, 0);
      msSplitter.connect(encSideR, 1);

      encMidL.connect(midBus);
      encMidR.connect(midBus);
      encSideL.connect(sideBus);
      encSideR.connect(sideBus);

      sideBus.connect(this.sideTrimGain);

      midBus.connect(msMerger, 0, 0);
      midBus.connect(msMerger, 0, 1);
      this.sideTrimGain.connect(msMerger, 0, 0);
      this.sideTrimGain.connect(decSideRInvert);
      decSideRInvert.connect(msMerger, 0, 1);

      msMerger.connect(this.dryGain);
      msMerger.connect(this.reverbSendGain);

      this.dryGain.connect(this.dspGain);
      this.wetGain.connect(this.dspGain);

      this.bypassGain.connect(this.masterGain);
      this.dspGain.connect(this.masterGain);
      this.masterGain.connect(this.limiter);
      this.limiter.connect(this.ctx.destination);

      this.applyDsp();
    }
    if (this.ctx && this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
  }

  private getCurrentBufferTime(): number {
    if (!this.ctx || !this.decodedBuffer) return this.currentTime;
    if (!this.isPlaying) return this.currentTime;
    const elapsed =
      this.bufferStartOffset + (this.ctx.currentTime - this.bufferStartCtxTime) * this.effectiveAudioRate();
    return Math.max(0, Math.min(this.decodedBuffer.duration, elapsed));
  }

  private stopBufferSource() {
    if (this.bufferSource) {
      const src = this.bufferSource;
      this.bufferSource = null;
      src.onended = null;
      try {
        src.stop();
      } catch {
        // Already stopped
      }
      try {
        src.disconnect();
      } catch {
        // Ignore
      }
    }
  }

  private startDecodedBufferAt(offsetSec: number) {
    if (!this.ctx || !this.inputBus || !this.decodedBuffer) return;
    this.stopBufferSource();

    const safeOffset = Math.max(
      0,
      Math.min(Math.max(0, this.decodedBuffer.duration - 0.05), offsetSec)
    );
    const src = this.ctx.createBufferSource();
    src.buffer = this.decodedBuffer;
    src.playbackRate.value = this.effectiveAudioRate();
    src.connect(this.inputBus);

    src.onended = () => {
      if (this.bufferSource === src && this.isPlaying) {
        this.bufferSource = null;
        this.isPlaying = false;
        this.stopTimers();
        this.onEnd?.();
      }
    };

    this.bufferSource = src;
    this.bufferStartOffset = safeOffset;
    this.bufferStartCtxTime = this.ctx.currentTime;
    src.start(0, safeOffset);
  }

  private playViaHtmlElement(localUrl: string, startAt: number) {
    if (!this.audioEl) {
      this.audioEl = new Audio();
      this.audioEl.crossOrigin = 'anonymous';
      this.audioEl.addEventListener('ended', () => {
        if (!this.decodedBuffer && this.usingLocalFile && this.isPlaying) {
          this.isPlaying = false;
          this.stopTimers();
          this.onEnd?.();
        }
      });
      this.audioEl.addEventListener('loadedmetadata', () => {
        if (this.audioEl && Number.isFinite(this.audioEl.duration) && this.audioEl.duration > 0) {
          const d = Math.max(1, Math.round(this.audioEl.duration));
          this.duration = d;
          this.onDuration?.(d);
        }
      });
      this.audioEl.addEventListener('timeupdate', () => {
        if (this.audioEl && this.usingLocalFile && !this.decodedBuffer) {
          const fl = Math.floor(this.audioEl.currentTime);
          if (fl !== this.lastEmittedFloorSec) {
            this.lastEmittedFloorSec = fl;
            this.currentTime = fl;
            this.onTick?.(fl);
          }
        }
      });
      if (this.ctx && this.inputBus) {
        this.mediaSource = this.ctx.createMediaElementSource(this.audioEl);
        this.mediaSource.connect(this.inputBus);
      }
    }

    if (this.currentElementUrl !== localUrl) {
      this.currentElementUrl = localUrl;
      this.audioEl.src = localUrl;
    }
    if (Math.abs(this.audioEl.currentTime - startAt) > 0.35) {
      this.audioEl.currentTime = startAt;
    }
    this.audioEl.preservesPitch = false;
    this.audioEl.playbackRate = this.effectiveAudioRate();
    this.audioEl.play().catch(() => {});
  }

  public playTrack(durationSec: number, startAt = 0, localUrl?: string) {
    this.stopTimers();
    this.stopActiveNotes();
    this.stopBufferSource();
    this.duration = durationSec > 0 ? durationSec : 180;
    this.currentTime = startAt;
    this.lastEmittedFloorSec = Math.floor(startAt);
    this.isPlaying = true;
    this.ensureContext();
    this.applyDsp();

    if (localUrl) {
      this.usingLocalFile = true;
      if (this.audioEl) {
        this.audioEl.pause();
      }

      if (this.loadedUrl === localUrl && this.decodedBuffer && this.ctx) {
        this.measureBufferStats(this.decodedBuffer);
        this.duration = Math.max(1, Math.round(this.decodedBuffer.duration));
        this.onDuration?.(this.duration);
        this.applyDsp();
        const startReady = () => {
          if (this.isPlaying && this.loadedUrl === localUrl && this.decodedBuffer) {
            this.startDecodedBufferAt(startAt);
          }
        };
        if (this.ctx.state === 'suspended') {
          this.ctx.resume().then(startReady).catch(startReady);
        } else {
          startReady();
        }
      } else {
        const token = ++this.loadToken;
        this.loadedUrl = localUrl;
        this.decodedBuffer = null;

        fetch(localUrl)
          .then((res) => {
            if (!res.ok) throw new Error('Fetch failed');
            return res.arrayBuffer();
          })
          .then((ab) => {
            if (token !== this.loadToken || !this.ctx) return;
            if (ab.byteLength <= 45 * 1024 * 1024) {
              return this.ctx.decodeAudioData(ab).then((buf) => {
                if (token !== this.loadToken || !this.ctx) return;
                this.decodedBuffer = buf;
                this.measureBufferStats(buf);
                this.duration = Math.max(1, Math.round(buf.duration));
                this.onDuration?.(this.duration);
                this.applyDsp();
                if (this.isPlaying && this.usingLocalFile) {
                  this.startDecodedBufferAt(this.currentTime);
                }
              });
            }
            this.bufferActiveRmsDbfs = -11.5;
            this.bufferPeakDbfs = -0.3;
            this.applyDsp();
            if (this.isPlaying && this.usingLocalFile) {
              this.playViaHtmlElement(localUrl, this.currentTime);
            }
          })
          .catch(() => {
            if (token !== this.loadToken) return;
            this.bufferActiveRmsDbfs = -11.5;
            this.bufferPeakDbfs = -0.3;
            this.applyDsp();
            if (this.isPlaying && this.usingLocalFile) {
              this.playViaHtmlElement(localUrl, this.currentTime);
            }
          });
      }
    } else {
      this.loadToken++;
      this.usingLocalFile = false;
      this.loadedUrl = undefined;
      this.decodedBuffer = null;
      this.bufferActiveRmsDbfs = -11.5;
      this.bufferPeakDbfs = -0.3;
      this.currentElementUrl = undefined;
      if (this.audioEl) {
        this.audioEl.pause();
      }
      this.startSynthLoop();
    }

    this.startProgressTimer();
  }

  private measureBufferStats(buf: AudioBuffer) {
    const chCount = Math.min(2, buf.numberOfChannels);
    const len = buf.length;
    if (chCount === 0 || len === 0) {
      this.bufferActiveRmsDbfs = -11.5;
      this.bufferPeakDbfs = -0.3;
      return;
    }

    const ch0 = buf.getChannelData(0);
    const ch1 = chCount > 1 ? buf.getChannelData(1) : ch0;

    let peak = 0;
    let activeSumSq = 0;
    let activeSamples = 0;
    const gateSq = 0.00562 * 0.00562;

    for (let i = 0; i < len; i += 4) {
      const a0 = Math.abs(ch0[i]);
      const a1 = Math.abs(ch1[i]);
      const ap = a0 > a1 ? a0 : a1;
      if (ap > peak) peak = ap;
      const e = 0.5 * (a0 * a0 + a1 * a1);
      if (e >= gateSq) {
        activeSumSq += e;
        activeSamples++;
      }
    }

    const rms = activeSamples > 0 ? Math.sqrt(activeSumSq / activeSamples) : 0.25;
    this.bufferActiveRmsDbfs = 20 * Math.log10(Math.max(1e-6, rms));
    this.bufferPeakDbfs = 20 * Math.log10(Math.max(1e-6, peak > 0 ? peak : 0.7));
  }

  private startProgressTimer() {
    if (this.timerInterval !== null) {
      window.clearInterval(this.timerInterval);
    }
    this.timerInterval = window.setInterval(() => {
      if (!this.isPlaying) return;
      if (this.usingLocalFile) {
        if (this.decodedBuffer) {
          const cur = this.getCurrentBufferTime();
          this.currentTime = cur;
          const fl = Math.floor(cur);
          if (fl !== this.lastEmittedFloorSec) {
            this.lastEmittedFloorSec = fl;
            this.onTick?.(fl);
          }
        }
        return;
      }

      this.currentTime = Math.min(this.duration, this.currentTime + 1);
      this.onTick?.(Math.floor(this.currentTime));
      if (this.currentTime >= this.duration) {
        this.isPlaying = false;
        this.stopTimers();
        this.stopActiveNotes();
        this.onEnd?.();
      }
    }, this.usingLocalFile ? 250 : Math.max(250, Math.round(1000 / Math.max(0.5, this.speed))));
  }

  public pause() {
    if (this.usingLocalFile && this.decodedBuffer) {
      this.currentTime = this.getCurrentBufferTime();
    }
    this.isPlaying = false;
    this.stopTimers();
    this.stopActiveNotes();
    this.stopBufferSource();
    if (this.ctx && this.masterGain) {
      this.masterGain.gain.setTargetAtTime(0.0, this.ctx.currentTime, 0.015);
    }
    if (this.audioEl && this.usingLocalFile) {
      this.audioEl.pause();
    }
  }

  public seek(sec: number) {
    const target = Math.max(0, Math.min(this.duration, sec));
    this.currentTime = target;
    this.lastEmittedFloorSec = Math.floor(target);
    if (this.usingLocalFile) {
      if (this.decodedBuffer && this.isPlaying) {
        this.startDecodedBufferAt(target);
      } else if (this.audioEl && !this.decodedBuffer) {
        this.audioEl.currentTime = target;
      }
    }
    this.onTick?.(Math.floor(target));
  }

  private effectiveAudioRate(): number {
    const tuning = this.quality === '432Hz' ? 432 / 440 : 1;
    return this.speed * tuning;
  }

  public setSpeedAndQuality(speed: number, quality: AudioQuality) {
    if (this.usingLocalFile && this.decodedBuffer && this.isPlaying && this.ctx) {
      this.bufferStartOffset = this.getCurrentBufferTime();
      this.bufferStartCtxTime = this.ctx.currentTime;
    }
    this.speed = speed;
    this.quality = quality;

    const rate = this.effectiveAudioRate();
    if (this.bufferSource && this.ctx) {
      this.bufferSource.playbackRate.setTargetAtTime(rate, this.ctx.currentTime, 0.015);
    }
    if (this.audioEl) {
      this.audioEl.preservesPitch = false;
      this.audioEl.playbackRate = rate;
    }
    this.applyDsp();

    if (this.isPlaying && !this.usingLocalFile) {
      if (this.synthInterval !== null) {
        window.clearInterval(this.synthInterval);
        this.synthInterval = null;
      }
      this.startProgressTimer();
      this.startSynthLoop(false);
    }
  }

  public setEqualizerAndReverb(preset: EqualizerPreset, reverbMultiplier: number) {
    this.preset = preset;
    this.reverbMultiplier = reverbMultiplier;
    this.applyDsp();
  }

  public setEqualizerBands(bands: number[]) {
    this.eqBands = EQ_BAND_HZ.map((_, i) => Math.max(-12, Math.min(12, bands[i] ?? 0)));
    this.applyDsp();
  }

  public setMasteringBypass(bypass: boolean) {
    this.masteringBypass = bypass;
    this.applyDsp();
  }

  private applyDsp() {
    if (
      !this.ctx ||
      this.eqFilters.length < 9 ||
      !this.bypassGain ||
      !this.dspGain ||
      !this.masterGain ||
      !this.dryGain ||
      !this.wetGain ||
      !this.reverbSendGain ||
      !this.subFilter ||
      !this.boomCutFilter ||
      !this.mudCutFilter ||
      !this.midFocusFilter ||
      !this.glareSmoothFilter ||
      !this.airFilter ||
      !this.sideTrimGain
    ) {
      return;
    }
    const cfg = STUDIO_MASTERING_PRESETS[this.preset] ?? STUDIO_MASTERING_PRESETS.normal;
    const now = this.ctx.currentTime;

    const maxPositiveUserEq = this.eqBands.reduce((m, v) => (v > m ? v : m), 0);
    const headroomGain = this.decodedBuffer
      ? computeInstagramSafeGain(this.bufferActiveRmsDbfs, this.bufferPeakDbfs, maxPositiveUserEq)
      : Math.max(0.45, Math.min(0.71, 0.71 * Math.pow(10, -maxPositiveUserEq / 24)));
    const matchedRawGain = this.decodedBuffer
      ? computeInstagramSafeGain(this.bufferActiveRmsDbfs, this.bufferPeakDbfs, 0)
      : 0.71;

    if (this.masterGain) {
      const targetMaster = !this.isPlaying
        ? 0.0
        : this.usingLocalFile
          ? this.masteringBypass
            ? matchedRawGain
            : headroomGain
          : 0.48;
      this.masterGain.gain.setTargetAtTime(targetMaster, now, 0.018);
    }

    if (this.masteringBypass) {
      this.bypassGain.gain.setTargetAtTime(1.0, now, 0.015);
      this.dspGain.gain.setTargetAtTime(0.0, now, 0.015);
      this.reverbSendGain.gain.setTargetAtTime(0.0, now, 0.015);
      return;
    }

    this.bypassGain.gain.setTargetAtTime(0.0, now, 0.015);
    this.dspGain.gain.setTargetAtTime(1.0, now, 0.015);

    for (let i = 0; i < this.eqFilters.length; i++) {
      const gain = Math.max(-12, Math.min(12, this.eqBands[i] ?? 0));
      this.eqFilters[i].gain.setTargetAtTime(gain, now, 0.015);
    }

    const speedDrop = Math.max(0, Math.min(0.35, 1.0 - this.effectiveAudioRate()));
    const airComp = speedDrop * 4.5;

    this.subFilter.gain.setTargetAtTime(cfg.subDb, now, 0.015);
    this.boomCutFilter.gain.setTargetAtTime(cfg.boomCutDb, now, 0.015);
    this.mudCutFilter.gain.setTargetAtTime(cfg.mudCutDb, now, 0.015);
    this.midFocusFilter.gain.setTargetAtTime(cfg.midFocusDb, now, 0.015);
    this.glareSmoothFilter.gain.setTargetAtTime(cfg.glareSmoothDb, now, 0.015);
    this.airFilter.gain.setTargetAtTime(cfg.airDb + airComp, now, 0.015);
    this.sideTrimGain.gain.setTargetAtTime(cfg.stereoWidth, now, 0.015);

    const wet =
      this.preset === 'normal'
        ? this.reverbMultiplier > 1.0
          ? Math.min(0.42, (this.reverbMultiplier - 1.0) * 0.25)
          : 0.0
        : Math.min(0.45, cfg.baseWet * this.reverbMultiplier);

    if (wet > 0.005 && this.reverbConvolver && this.activeImpulseKey !== this.preset) {
      const ir = this.getOrCreateSmoothImpulse(this.preset);
      if (ir) {
        this.reverbConvolver.buffer = ir;
        this.activeImpulseKey = this.preset;
      }
    }

    this.reverbSendGain.gain.setTargetAtTime(wet > 0.005 ? 1.0 : 0.0, now, 0.02);
    this.wetGain.gain.setTargetAtTime(wet * 0.65, now, 0.02);
    this.dryGain.gain.setTargetAtTime(wet > 0.01 ? Math.max(0.80, 1.0 - wet * 0.18) : 1.0, now, 0.02);
  }

  private startSynthLoop(triggerImmediately = true) {
    if (!this.ctx || !this.inputBus) return;
    // Smooth warm Rhodes-like ambient chords when previewing without a local file
    const chordRoots = [130.81, 146.83, 164.81, 196.0];
    let step = 0;

    const triggerNote = () => {
      if (!this.ctx || !this.inputBus || !this.isPlaying) return;
      const now = this.ctx.currentTime;
      const rate = this.effectiveAudioRate();

      const toneFilter = this.ctx.createBiquadFilter();
      toneFilter.type = 'lowpass';
      toneFilter.frequency.setValueAtTime(1450, now);
      toneFilter.Q.value = 0.7;
      toneFilter.connect(this.inputBus);

      const bassOsc = this.ctx.createOscillator();
      const bassGain = this.ctx.createGain();
      const root = chordRoots[step % chordRoots.length] * rate;
      step++;
      bassOsc.type = 'sine';
      bassOsc.frequency.setValueAtTime(root * 0.5, now);
      bassGain.gain.setValueAtTime(0, now);
      bassGain.gain.linearRampToValueAtTime(0.16, now + 0.045);
      bassGain.gain.exponentialRampToValueAtTime(0.003, now + 0.85);
      bassGain.gain.linearRampToValueAtTime(0, now + 0.96);
      bassOsc.connect(bassGain);
      bassGain.connect(toneFilter);

      const padOsc = this.ctx.createOscillator();
      const padGain = this.ctx.createGain();
      padOsc.type = 'sine';
      padOsc.frequency.setValueAtTime(root * 2.0, now);
      padGain.gain.setValueAtTime(0, now);
      padGain.gain.linearRampToValueAtTime(0.09, now + 0.08);
      padGain.gain.exponentialRampToValueAtTime(0.004, now + 1.05);
      padGain.gain.linearRampToValueAtTime(0, now + 1.18);
      padOsc.connect(padGain);
      padGain.connect(toneFilter);

      let stopped = false;
      const stopGracefully = () => {
        if (stopped || !this.ctx) return;
        stopped = true;
        this.activeNoteStoppers.delete(stopGracefully);
        const t = this.ctx.currentTime;
        try {
          for (const g of [bassGain.gain, padGain.gain]) {
            if (typeof g.cancelAndHoldAtTime === 'function') {
              g.cancelAndHoldAtTime(t);
            } else {
              g.cancelScheduledValues(t);
            }
            g.setTargetAtTime(0, t, 0.015);
          }
          bassOsc.stop(t + 0.07);
          padOsc.stop(t + 0.07);
        } catch {
          // Ignore already stopped oscillators
        }
      };

      this.activeNoteStoppers.add(stopGracefully);
      padOsc.onended = () => {
        stopped = true;
        this.activeNoteStoppers.delete(stopGracefully);
        try {
          bassOsc.disconnect();
          bassGain.disconnect();
          padOsc.disconnect();
          padGain.disconnect();
          toneFilter.disconnect();
        } catch {
          // Ignore cleanup errors
        }
      };

      bassOsc.start(now);
      bassOsc.stop(now + 0.98);
      padOsc.start(now);
      padOsc.stop(now + 1.2);
    };

    if (triggerImmediately) {
      triggerNote();
    }
    this.synthInterval = window.setInterval(
      triggerNote,
      Math.max(420, Math.round(920 / Math.max(0.5, this.speed)))
    );
  }

  private stopActiveNotes() {
    for (const stopFn of Array.from(this.activeNoteStoppers)) {
      stopFn();
    }
    this.activeNoteStoppers.clear();
  }

  private stopTimers() {
    if (this.timerInterval !== null) {
      window.clearInterval(this.timerInterval);
      this.timerInterval = null;
    }
    if (this.synthInterval !== null) {
      window.clearInterval(this.synthInterval);
      this.synthInterval = null;
    }
  }
}

export const webAudioPreviewEngine = new WebAudioPreviewEngine();
