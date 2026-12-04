export interface PreviewTrack {
  id: string;
  title: string;
  artist: string;
  album: string;
  duration: number;
  genre: string;
  isVipExclusive: boolean;
  isLocal: boolean;
  localFileUrl?: string;
}

export interface PreviewPlaylist {
  id: string;
  title: string;
  curator: string;
  trackCountLabel: string;
  trackIds: string[];
}

export type EqualizerPreset = 'normal' | 'room' | 'hall' | 'stadium' | 'plate' | 'studio';
export type AudioQuality = '432Hz' | '440Hz';

export function formatAudioFrequency(quality: AudioQuality): string {
  return quality === '432Hz' ? '432 Hz' : '440 Hz';
}
export type RepeatMode = 'off' | 'all' | 'one';

export function stepMultiplier(
  current: number,
  delta: number,
  min: number,
  max: number
): number {
  const next = Number((current + delta).toFixed(2));
  if (next < min) return Number(min.toFixed(2));
  if (next > max) return Number(max.toFixed(2));
  return next;
}

export type EqProfileId = 'normal' | 'pop' | 'classic' | 'jazz' | 'rock' | 'custom';

export const EQ_BAND_FREQUENCIES = [
  '63',
  '125',
  '250',
  '500',
  '1k',
  '2k',
  '4k',
  '8k',
  '16k',
] as const;

export const EQ_BAND_HZ = [63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000] as const;

export const DEFAULT_EQ_BANDS: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0];

export const EQ_PROFILE_PRESETS: Record<Exclude<EqProfileId, 'custom'>, number[]> = {
  normal: [0, 0, 0, 0, 0, 0, 0, 0, 0],
  pop: [1.5, 3, 4, 2, -1, 1, 3.5, 4.5, 3],
  classic: [4, 3, 2, 0, -1, 0, 2.5, 3.5, 4],
  jazz: [3.5, 2, -1, 2, 3.5, 2.5, 1, 2.5, 3],
  rock: [5, 4, 2, -1.5, -2, 1, 3.5, 5, 5.5],
};

export function getEqProfileBands(profile: EqProfileId, customBands: number[]): number[] {
  if (profile === 'custom') {
    return EQ_BAND_FREQUENCIES.map((_, i) => stepEqBand(customBands[i] ?? 0, 0));
  }
  return [...EQ_PROFILE_PRESETS[profile]];
}

export function stepEqBand(current: number, delta: number, min = -12, max = 12): number {
  const next = Number((current + delta).toFixed(1));
  if (next < min) return min;
  if (next > max) return max;
  return next;
}

export function formatEqDb(db: number): string {
  const rounded = Number(db.toFixed(1));
  if (rounded > 0) return `+${rounded.toFixed(1)} dB`;
  if (rounded < 0) return `${rounded.toFixed(1)} dB`;
  return '0.0 dB';
}

export interface MasteringPresetCurve {
  subDb: number;
  boomCutDb: number;
  mudCutDb: number;
  midFocusDb: number;
  glareSmoothDb: number;
  airDb: number;
  baseWet: number;
  stereoWidth: number;
}

export const STUDIO_MASTERING_PRESETS: Record<EqualizerPreset, MasteringPresetCurve> = {
  normal: { subDb: -0.6, boomCutDb: -2.4, mudCutDb: -2.4, midFocusDb: 1.2, glareSmoothDb: -2.1, airDb: 2.8, baseWet: 0.0, stereoWidth: 1.0 },
  studio: { subDb: -0.4, boomCutDb: -2.2, mudCutDb: -2.4, midFocusDb: 1.3, glareSmoothDb: -1.9, airDb: 3.0, baseWet: 0.09, stereoWidth: 1.04 },
  room: { subDb: -0.6, boomCutDb: -2.4, mudCutDb: -2.3, midFocusDb: 1.1, glareSmoothDb: -2.1, airDb: 2.6, baseWet: 0.14, stereoWidth: 1.06 },
  hall: { subDb: -0.2, boomCutDb: -2.4, mudCutDb: -2.6, midFocusDb: 1.2, glareSmoothDb: -2.2, airDb: 2.9, baseWet: 0.21, stereoWidth: 1.10 },
  plate: { subDb: -0.9, boomCutDb: -2.5, mudCutDb: -2.4, midFocusDb: 1.4, glareSmoothDb: -1.7, airDb: 3.2, baseWet: 0.17, stereoWidth: 1.08 },
  stadium: { subDb: 0.1, boomCutDb: -2.5, mudCutDb: -2.7, midFocusDb: 1.3, glareSmoothDb: -2.0, airDb: 3.1, baseWet: 0.27, stereoWidth: 1.12 },
};

function gaussianLogBump(freqHz: number, centerHz: number, sigmaOctaves: number): number {
  if (freqHz <= 0 || centerHz <= 0) return 0;
  const octDist = Math.log2(freqHz / centerHz);
  const z = octDist / sigmaOctaves;
  return Math.exp(-0.5 * z * z);
}

export function interpolateUserEqDb(freqHz: number, userBandsDb: number[]): number {
  const bands = EQ_BAND_HZ.map((_, i) => stepEqBand(userBandsDb[i] ?? 0, 0));
  if (freqHz <= EQ_BAND_HZ[0]) return bands[0];
  const lastIdx = EQ_BAND_HZ.length - 1;
  if (freqHz >= EQ_BAND_HZ[lastIdx]) return bands[lastIdx];

  const logTarget = Math.log2(freqHz);
  for (let i = 0; i < lastIdx; i++) {
    const f0 = EQ_BAND_HZ[i];
    const f1 = EQ_BAND_HZ[i + 1];
    if (freqHz >= f0 && freqHz <= f1) {
      const l0 = Math.log2(f0);
      const l1 = Math.log2(f1);
      const t = (logTarget - l0) / Math.max(1e-6, l1 - l0);
      return bands[i] + (bands[i + 1] - bands[i]) * t;
    }
  }
  return 0;
}

export function computeInstagramSafeGain(
  activeRmsDbfs: number,
  samplePeakDbfs: number,
  maxPositiveUserEqDb = 0
): number {
  const safeRms = Number.isFinite(activeRmsDbfs) ? activeRmsDbfs : -14.1;
  const safePeak = Number.isFinite(samplePeakDbfs) ? samplePeakDbfs : -1.0;
  const eqPadDb = Math.max(0, maxPositiveUserEqDb) * 0.85;

  // ITU-R BS.1770 stereo integrated LUFS sits ~0.7 dB above gated RMS for pop/club tracks
  const estimatedInputLufs = safeRms + 0.7;
  const targetLufs = -14.1;
  const peakCeilingDbfs = -3.3 - eqPadDb;

  const gNorm = Math.pow(10, (targetLufs - estimatedInputLufs) / 20);
  const gPeak = Math.pow(10, (peakCeilingDbfs - safePeak) / 20);
  const gSafe = Math.min(gNorm, gPeak);

  return Math.max(0.35, Math.min(1.35, Number(gSafe.toFixed(4))));
}

export function computeMasteringContourDb(
  freqHz: number,
  preset: EqualizerPreset,
  effectiveSpeed = 1.0
): number {
  const cfg = STUDIO_MASTERING_PRESETS[preset] ?? STUDIO_MASTERING_PRESETS.normal;
  const speedDrop = Math.max(0, Math.min(0.35, 1.0 - effectiveSpeed));
  const airCompensationDb = speedDrop * 4.5;
  // Mirror steep <28Hz subsonic rolloff (+24..34 dB/oct measured in Instagram recordings)
  const subsonicTrimDb =
    freqHz > 0 ? -10 * Math.log10(1 + Math.pow(28 / freqHz, 8)) : 0;

  return (
    subsonicTrimDb +
    cfg.subDb * gaussianLogBump(freqHz, 52, 0.42) +
    cfg.boomCutDb * gaussianLogBump(freqHz, 125, 0.52) +
    cfg.mudCutDb * gaussianLogBump(freqHz, 330, 0.55) +
    cfg.midFocusDb * gaussianLogBump(freqHz, 950, 0.42) +
    cfg.glareSmoothDb * gaussianLogBump(freqHz, 3400, 0.68) +
    (cfg.airDb + airCompensationDb) * gaussianLogBump(freqHz, 11500, 0.72)
  );
}

export function computeEffectiveBandDb(
  freqHz: number,
  userBandsDb: number[],
  preset: EqualizerPreset,
  effectiveSpeed = 1.0
): number {
  const total =
    interpolateUserEqDb(freqHz, userBandsDb) +
    computeMasteringContourDb(freqHz, preset, effectiveSpeed);
  return Math.max(-12, Math.min(12, Number(total.toFixed(2))));
}

export function formatMultiplier(value: number): string {
  return `×${value.toFixed(2)}`;
}

export function formatDuration(seconds: number): string {
  const safe = Math.max(0, Math.floor(seconds));
  const mins = Math.floor(safe / 60);
  const secs = safe % 60;
  return `${mins}:${secs < 10 ? `0${secs}` : secs}`;
}

export function filterTracks(tracks: PreviewTrack[], query: string): PreviewTrack[] {
  const clean = query.trim().toLowerCase();
  if (!clean) return tracks;
  return tracks.filter(
    (t) =>
      t.title.toLowerCase().includes(clean) ||
      t.artist.toLowerCase().includes(clean) ||
      t.album.toLowerCase().includes(clean)
  );
}

export function getNextTrackIndex(
  currentIndex: number,
  total: number,
  isShuffle: boolean
): number {
  if (total <= 0) return 0;
  if (currentIndex < 0) return 0;
  if (isShuffle && total > 1) {
    return (currentIndex + 2) % total;
  }
  return (currentIndex + 1) % total;
}

export function getPreviousTrackIndex(currentIndex: number, total: number): number {
  if (total <= 0) return 0;
  if (currentIndex < 0) return 0;
  return (currentIndex - 1 + total) % total;
}

export interface OrbBoundsInsets {
  top: number;
  right: number;
  bottom: number;
  left: number;
}

export function getTrackProgressRatio(currentTime: number, duration: number): number {
  if (!Number.isFinite(duration) || duration <= 0) return 0;
  if (!Number.isFinite(currentTime) || currentTime <= 0) return 0;
  return Math.min(1, Math.max(0, currentTime / duration));
}

export function clampOrbPosition(
  x: number,
  y: number,
  containerWidth: number,
  containerHeight: number,
  orbSize: number,
  insets: OrbBoundsInsets = { top: 44, right: 10, bottom: 12, left: 10 }
): { x: number; y: number } {
  const minX = insets.left;
  const maxX = Math.max(minX, containerWidth - orbSize - insets.right);
  const minY = insets.top;
  const maxY = Math.max(minY, containerHeight - orbSize - insets.bottom);
  return {
    x: Math.min(maxX, Math.max(minX, x)),
    y: Math.min(maxY, Math.max(minY, y)),
  };
}

export type DropletPhase = 'idle' | 'drag' | 'glide' | 'settle';

export interface DropletState {
  x: number;
  y: number;
  vx: number;
  vy: number;
  dirX: number;
  dirY: number;
  phase: DropletPhase;
}

export interface DropletDeform {
  angleDeg: number;
  scaleX: number;
  scaleY: number;
  stretch: number;
}

export interface PortalChord {
  tExit: number;
  tEntry: number;
  length: number;
  ux: number;
  uy: number;
}

export function wrapCoord(value: number, span: number): number {
  if (!Number.isFinite(span) || span <= 0) return 0;
  const r = value % span;
  return r < 0 ? r + span : r;
}

/**
 * Computes the collinear chord of the line passing through center (cx, cy) along
 * unit direction (ux, uy) inside [0, width] x [0, height].
 */
export function computeCollinearPortalChord(
  cx: number,
  cy: number,
  dirX: number,
  dirY: number,
  width: number,
  height: number
): PortalChord {
  const mag = Math.hypot(dirX, dirY);
  const ux = mag > 1e-6 ? dirX / mag : 1;
  const uy = mag > 1e-6 ? dirY / mag : 0;

  // Signed distances from current center to box walls along +u (tExit) and -u (tEntry)
  const txFwd = ux > 1e-6 ? (width - cx) / ux : ux < -1e-6 ? (0 - cx) / ux : Infinity;
  const tyFwd = uy > 1e-6 ? (height - cy) / uy : uy < -1e-6 ? (0 - cy) / uy : Infinity;
  const tExit = Math.min(txFwd, tyFwd);

  const txBack = ux > 1e-6 ? cx / ux : ux < -1e-6 ? (cx - width) / ux : Infinity;
  const tyBack = uy > 1e-6 ? cy / uy : uy < -1e-6 ? (cy - height) / uy : Infinity;
  const tEntry = Math.min(txBack, tyBack);

  const safeExit = Number.isFinite(tExit) ? tExit : 0;
  const safeEntry = Number.isFinite(tEntry) ? tEntry : 0;
  const length = Math.max(1, safeExit + safeEntry);

  return { tExit: safeExit, tEntry: safeEntry, length, ux, uy };
}

/**
 * Advances / wraps center (cx, cy) strictly along its collinear travel line
 * through the screen rectangle so crossing any boundary enters at the collinear
 * opposite boundary point on the exact same line.
 */
export function wrapCenterAlongLine(
  cx: number,
  cy: number,
  dirX: number,
  dirY: number,
  width: number,
  height: number,
  margin = 0
): { cx: number; cy: number; ux: number; uy: number } {
  const chord = computeCollinearPortalChord(cx, cy, dirX, dirY, width, height);
  let ncx = cx;
  let ncy = cy;

  // If center stepped past exit boundary + margin, wrap backwards along chord by chord.length.
  // If stepped before entry boundary - margin, wrap forward along chord.
  if (chord.tExit < -margin) {
    const k = Math.floor(-chord.tExit / chord.length) + 1;
    ncx -= k * chord.length * chord.ux;
    ncy -= k * chord.length * chord.uy;
  } else if (chord.tEntry < -margin) {
    const k = Math.floor(-chord.tEntry / chord.length) + 1;
    ncx += k * chord.length * chord.ux;
    ncy += k * chord.length * chord.uy;
  }

  // Clamp strictly inside [-margin, width + margin] x [-margin, height + margin]
  ncx = Math.min(width + margin, Math.max(-margin, ncx));
  ncy = Math.min(height + margin, Math.max(-margin, ncy));

  return { cx: ncx, cy: ncy, ux: chord.ux, uy: chord.uy };
}

/**
 * Pure per-axis toroidal wrap with hysteresis margin for touch dragging.
 * Prevents cross-axis teleportation or edge-tremor ping-pong when holding/sliding along walls.
 */
export function wrapDragCenter(
  cx: number,
  cy: number,
  width: number,
  height: number,
  margin = 16
): { cx: number; cy: number } {
  let nx = cx;
  let ny = cy;
  if (nx > width + margin || nx < -margin) {
    nx = wrapCoord(nx, width);
  }
  if (ny > height + margin || ny < -margin) {
    ny = wrapCoord(ny, height);
  }
  return { cx: nx, cy: ny };
}

/**
 * Pure toroidal portal copies keeping primary copy at index 0 under the user's finger.
 */
export function getToroidalDragCopies(
  x: number,
  y: number,
  orbSize: number,
  containerWidth: number,
  containerHeight: number
): Array<{ x: number; y: number }> {
  const w = Math.max(orbSize, containerWidth);
  const h = Math.max(orbSize, containerHeight);
  const r = orbSize / 2;
  const cx = x + r;
  const cy = y + r;
  const copies: Array<{ x: number; y: number }> = [{ x, y }];

  const showLeft = cx > w - r - 1;
  const showRight = cx < r + 1;
  const showTop = cy > h - r - 1;
  const showBottom = cy < r + 1;

  if (showLeft) copies.push({ x: cx - w - r, y: cy - r });
  if (showRight) copies.push({ x: cx + w - r, y: cy - r });
  if (showTop) copies.push({ x: cx - r, y: cy - h - r });
  if (showBottom) copies.push({ x: cx - r, y: cy + h - r });
  if (showLeft && showTop) copies.push({ x: cx - w - r, y: cy - h - r });
  if (showLeft && showBottom) copies.push({ x: cx - w - r, y: cy + h - r });
  if (showRight && showTop) copies.push({ x: cx + w - r, y: cy - h - r });
  if (showRight && showBottom) copies.push({ x: cx + w - r, y: cy + h - r });

  return copies.slice(0, 4);
}

export function resolveToroidalSafeSettle(
  x: number,
  y: number,
  containerWidth: number,
  containerHeight: number,
  orbSize: number,
  insets: OrbBoundsInsets = { top: 40, right: 12, bottom: 76, left: 12 }
): { fromX: number; fromY: number; toX: number; toY: number } {
  const w = Math.max(orbSize, containerWidth);
  const h = Math.max(orbSize, containerHeight);
  const r = orbSize / 2;
  const normX = wrapCoord(x + r, w) - r;
  const normY = wrapCoord(y + r, h) - r;
  const copies = getToroidalDragCopies(normX, normY, orbSize, w, h);

  let bestCopy = copies[0];
  let bestTarget = clampOrbPosition(bestCopy.x, bestCopy.y, w, h, orbSize, insets);
  let bestDist = Math.hypot(bestTarget.x - bestCopy.x, bestTarget.y - bestCopy.y);

  for (let i = 1; i < copies.length; i++) {
    const c = copies[i];
    const t = clampOrbPosition(c.x, c.y, w, h, orbSize, insets);
    const d = Math.hypot(t.x - c.x, t.y - c.y);
    if (d < bestDist) {
      bestDist = d;
      bestCopy = c;
      bestTarget = t;
    }
  }

  return {
    fromX: bestCopy.x,
    fromY: bestCopy.y,
    toX: bestTarget.x,
    toY: bestTarget.y,
  };
}

/**
 * Computes normalized primary copy plus collinear mirror portal copy whenever
 * the droplet straddles any entry/exit wall along its active line of motion.
 */
export function getDropletWrapCopies(
  x: number,
  y: number,
  orbSize: number,
  containerWidth: number,
  containerHeight: number,
  dirX = 1,
  dirY = 0,
  preservePrimaryOutside = false
): Array<{ x: number; y: number }> {
  const w = Math.max(orbSize, containerWidth);
  const h = Math.max(orbSize, containerHeight);
  const r = orbSize / 2;

  const { cx, cy, ux, uy } = wrapCenterAlongLine(
    x + r,
    y + r,
    dirX,
    dirY,
    w,
    h,
    preservePrimaryOutside ? 14 : 0
  );
  const chord = computeCollinearPortalChord(cx, cy, ux, uy, w, h);

  const copies: Array<{ x: number; y: number }> = [{ x: cx - r, y: cy - r }];

  // Emerging partner at opposite end when approaching exit wall
  if (chord.tExit < r + 0.5) {
    copies.push({
      x: cx - chord.length * ux - r,
      y: cy - chord.length * uy - r,
    });
  }
  // Trailing partner still leaving exit wall just after wrapping to entry wall
  if (chord.tEntry < r + 0.5) {
    copies.push({
      x: cx + chord.length * ux - r,
      y: cy + chord.length * uy - r,
    });
  }

  return copies;
}

export function computeDropletDeform(vx: number, vy: number): DropletDeform {
  const speed = Math.hypot(vx, vy);
  if (speed < 25) {
    return { angleDeg: 0, scaleX: 1, scaleY: 1, stretch: 0 };
  }
  const stretch = Math.min(0.18, speed / 6000);
  const scaleX = 1 + stretch;
  const scaleY = 1 / Math.sqrt(scaleX);
  const angleDeg = (Math.atan2(vy, vx) * 180) / Math.PI;
  return { angleDeg, scaleX, scaleY, stretch };
}

/**
 * Eliminates tiny ±6° wrist/finger lift jitter on straight horizontal or vertical
 * throws so entering a side perpendicularly exits along the exact same line.
 * Diagonal throws (> 6° off axis) retain their exact free vector angle.
 */
export function stabilizeDropletVelocity(
  vx: number,
  vy: number,
  maxSpeed = 2200
): { vx: number; vy: number; speed: number } {
  const rawSpeed = Math.hypot(vx, vy);
  if (rawSpeed <= 0.001) return { vx: 0, vy: 0, speed: 0 };

  let nvx = vx;
  let nvy = vy;
  const axisThreshold = Math.tan((6 * Math.PI) / 180); // ~0.105

  if (Math.abs(nvx) > 0 && Math.abs(nvy) / Math.abs(nvx) <= axisThreshold) {
    nvy = 0;
  } else if (Math.abs(nvy) > 0 && Math.abs(nvx) / Math.abs(nvy) <= axisThreshold) {
    nvx = 0;
  }

  let speed = Math.hypot(nvx, nvy);
  if (speed > maxSpeed) {
    const ratio = maxSpeed / speed;
    nvx *= ratio;
    nvy *= ratio;
    speed = maxSpeed;
  }

  return { vx: nvx, vy: nvy, speed };
}

/**
 * Picks the visual copy candidate closest to safe resting bounds so settling
 * off a straddled portal edge never visually teleports across the screen.
 */
export function resolveDropletSafeSettle(
  x: number,
  y: number,
  containerWidth: number,
  containerHeight: number,
  orbSize: number,
  insets: OrbBoundsInsets = { top: 40, right: 12, bottom: 76, left: 12 },
  dirX = 1,
  dirY = 0
): { fromX: number; fromY: number; toX: number; toY: number } {
  const w = Math.max(orbSize, containerWidth);
  const h = Math.max(orbSize, containerHeight);
  const copies = getDropletWrapCopies(x, y, orbSize, w, h, dirX, dirY);

  let bestCopy = copies[0];
  let bestTarget = clampOrbPosition(bestCopy.x, bestCopy.y, w, h, orbSize, insets);
  let bestDist = Math.hypot(bestTarget.x - bestCopy.x, bestTarget.y - bestCopy.y);

  for (let i = 1; i < copies.length; i++) {
    const c = copies[i];
    const t = clampOrbPosition(c.x, c.y, w, h, orbSize, insets);
    const d = Math.hypot(t.x - c.x, t.y - c.y);
    if (d < bestDist) {
      bestDist = d;
      bestCopy = c;
      bestTarget = t;
    }
  }

  return {
    fromX: bestCopy.x,
    fromY: bestCopy.y,
    toX: bestTarget.x,
    toY: bestTarget.y,
  };
}

export function stepWaterDropletPhysics(
  state: DropletState,
  dtSeconds: number,
  containerWidth: number,
  containerHeight: number,
  orbSize: number,
  insets: OrbBoundsInsets = { top: 40, right: 12, bottom: 76, left: 12 }
): DropletState {
  const dt = Math.min(0.05, Math.max(0.001, dtSeconds));
  const w = Math.max(orbSize, containerWidth);
  const h = Math.max(orbSize, containerHeight);
  const r = orbSize / 2;

  if (state.phase === 'glide') {
    const dirX = Math.hypot(state.vx, state.vy) > 1e-4 ? state.vx : state.dirX;
    const dirY = Math.hypot(state.vx, state.vy) > 1e-4 ? state.vy : state.dirY;
    const rawCx = state.x + r + state.vx * dt;
    const rawCy = state.y + r + state.vy * dt;
    const wrapped = wrapCenterAlongLine(rawCx, rawCy, dirX, dirY, w, h);
    const nextX = wrapped.cx - r;
    const nextY = wrapped.cy - r;

    const frictionDecay = Math.exp(-1.45 * dt);
    const nvx = state.vx * frictionDecay;
    const nvy = state.vy * frictionDecay;
    const speed = Math.hypot(nvx, nvy);

    if (speed < 34) {
      const { fromX, fromY, toX, toY } = resolveDropletSafeSettle(
        nextX,
        nextY,
        w,
        h,
        orbSize,
        insets,
        wrapped.ux,
        wrapped.uy
      );
      if (Math.hypot(toX - fromX, toY - fromY) < 0.75) {
        return {
          x: toX,
          y: toY,
          vx: 0,
          vy: 0,
          dirX: wrapped.ux,
          dirY: wrapped.uy,
          phase: 'idle',
        };
      }
      return {
        x: fromX,
        y: fromY,
        vx: 0,
        vy: 0,
        dirX: wrapped.ux,
        dirY: wrapped.uy,
        phase: 'settle',
      };
    }

    return {
      x: nextX,
      y: nextY,
      vx: nvx,
      vy: nvy,
      dirX: wrapped.ux,
      dirY: wrapped.uy,
      phase: 'glide',
    };
  }

  if (state.phase === 'settle') {
    const target = clampOrbPosition(state.x, state.y, w, h, orbSize, insets);
    const alpha = 1 - Math.exp(-15 * dt);
    const nextX = state.x + (target.x - state.x) * alpha;
    const nextY = state.y + (target.y - state.y) * alpha;
    if (Math.hypot(target.x - nextX, target.y - nextY) < 0.6) {
      return {
        x: target.x,
        y: target.y,
        vx: 0,
        vy: 0,
        dirX: state.dirX,
        dirY: state.dirY,
        phase: 'idle',
      };
    }
    return {
      x: nextX,
      y: nextY,
      vx: 0,
      vy: 0,
      dirX: state.dirX,
      dirY: state.dirY,
      phase: 'settle',
    };
  }

  return state;
}

export function getPlaylistTracks(
  allTracks: PreviewTrack[],
  playlist: PreviewPlaylist
): PreviewTrack[] {
  const byId = new Map(allTracks.map((t) => [t.id, t]));
  return playlist.trackIds
    .map((id) => byId.get(id))
    .filter((t): t is PreviewTrack => Boolean(t));
}

export interface PlaylistResumeEntry {
  trackId: string;
  positionSeconds: number;
}

export function resolvePlaylistStartTrack(
  playlistTracks: PreviewTrack[],
  resumeEntry: PlaylistResumeEntry | undefined,
  _isVip: boolean
): { track: PreviewTrack | null; positionSeconds: number } {
  if (playlistTracks.length === 0) {
    return { track: null, positionSeconds: 0 };
  }

  if (resumeEntry) {
    const resumed = playlistTracks.find((t) => t.id === resumeEntry.trackId);
    if (resumed) {
      const safePos = Math.max(
        0,
        Math.min(Math.max(0, resumed.duration - 1), Math.floor(resumeEntry.positionSeconds || 0))
      );
      return { track: resumed, positionSeconds: safePos };
    }
  }

  return { track: playlistTracks[0], positionSeconds: 0 };
}

export function getNextTrackOnAutoComplete(
  queue: PreviewTrack[],
  currentTrackId: string,
  isShuffle: boolean,
  repeatMode: RepeatMode,
  stopAtPlaylistEnd: boolean
): { nextTrack: PreviewTrack | null; completedPlaylist: boolean } {
  if (queue.length === 0) {
    return { nextTrack: null, completedPlaylist: false };
  }
  const idx = queue.findIndex((t) => t.id === currentTrackId);
  if (repeatMode === 'one' && idx >= 0) {
    return { nextTrack: queue[idx], completedPlaylist: false };
  }
  if (!isShuffle && stopAtPlaylistEnd && repeatMode === 'off' && idx === queue.length - 1) {
    return { nextTrack: null, completedPlaylist: true };
  }
  const nextIdx = getNextTrackIndex(idx, queue.length, isShuffle);
  return { nextTrack: queue[nextIdx], completedPlaylist: false };
}

export type TrackTapAction = 'select_and_play' | 'resume_or_play' | 'open_full_player';

export function getTrackTapAction(
  isCurrentInContext: boolean,
  isPlaying: boolean
): TrackTapAction {
  if (isCurrentInContext && isPlaying) {
    return 'open_full_player';
  }
  if (isCurrentInContext) {
    return 'resume_or_play';
  }
  return 'select_and_play';
}

export type ThemePreference = 'system' | 'light' | 'dark';
export type LanguagePreference = 'system' | 'ar' | 'en';

export function resolveIsDarkTheme(
  preference: ThemePreference,
  systemPrefersDark: boolean
): boolean {
  if (preference === 'dark') return true;
  if (preference === 'light') return false;
  return systemPrefersDark;
}

export function resolveIsArabicLanguage(
  preference: LanguagePreference,
  systemLocale: string
): boolean {
  if (preference === 'ar') return true;
  if (preference === 'en') return false;
  return systemLocale.trim().toLowerCase().startsWith('ar');
}

export function getTrackProgressSliderGradient(
  currentTime: number,
  duration: number,
  isDark = true
): string {
  const pct = (getTrackProgressRatio(currentTime, duration) * 100).toFixed(2);
  const inactive = isDark ? 'rgba(255,255,255,0.16)' : 'rgba(17,11,31,0.14)';
  return `linear-gradient(to right, #9333ea 0%, #c084fc ${pct}%, ${inactive} ${pct}%, ${inactive} 100%)`;
}

export type PagerSwipeOutcome = {
  targetIndex: number;
  switched: boolean;
};

export function clampPagerDragOffset(
  dx: number,
  currentIndex: number,
  totalPages: number,
  containerWidth: number
): number {
  const maxWidth = Math.max(240, containerWidth);
  const clamped = Math.max(-maxWidth, Math.min(maxWidth, dx));
  const atLeftEdge = currentIndex <= 0 && clamped > 0;
  const atRightEdge = currentIndex >= totalPages - 1 && clamped < 0;
  if (atLeftEdge || atRightEdge) {
    return Math.round(clamped * 0.28);
  }
  return clamped;
}

export function resolvePagerSwipeTarget(
  currentIndex: number,
  totalPages: number,
  dx: number,
  velocityPxPerSec: number,
  containerWidth: number
): PagerSwipeOutcome {
  const safeWidth = Math.max(240, containerWidth);
  const distanceThreshold = Math.min(22, Math.max(14, safeWidth * 0.055));
  const fastFlick = Math.abs(velocityPxPerSec) >= 110 && Math.abs(dx) >= 8;
  const crossedDistance = Math.abs(dx) >= distanceThreshold;

  if (!crossedDistance && !fastFlick) {
    return { targetIndex: currentIndex, switched: false };
  }

  // Finger left (dx < 0 / v < 0) advances rightwards (+1); finger right (dx > 0 / v > 0) returns leftwards (-1)
  const dir = Math.abs(dx) >= 8 ? (dx < 0 ? 1 : -1) : velocityPxPerSec < 0 ? 1 : -1;
  const nextIndex = Math.max(0, Math.min(totalPages - 1, currentIndex + dir));
  return {
    targetIndex: nextIndex,
    switched: nextIndex !== currentIndex,
  };
}

export type SettingsSubPageId =
  | 'main'
  | 'audio'
  | 'storage'
  | 'appearance'
  | 'notifications'
  | 'about'
  | 'privacy'
  | 'terms'
  | 'support';

export function resolveParentSettingsSubPage(subPage: SettingsSubPageId): SettingsSubPageId {
  switch (subPage) {
    case 'privacy':
    case 'terms':
    case 'support':
      return 'about';
    case 'audio':
    case 'storage':
    case 'appearance':
    case 'notifications':
    case 'about':
    case 'main':
    default:
      return 'main';
  }
}

export function clampSubPageDragOffset(
  dx: number,
  containerWidth: number,
  isArabic = false
): number {
  const maxWidth = Math.max(240, containerWidth);
  if (isArabic) {
    // In RTL Arabic UI, Settings sits on the rightmost tab: both left-to-right and right-to-left swipes track 1:1 back inside Settings cleanly
    return Math.max(-maxWidth, Math.min(maxWidth, dx));
  }
  if (dx <= 0) {
    // Soft rubber-band resistance if dragging left from a right-edge LTR subpage
    return Math.round(Math.max(-maxWidth, dx) * 0.22);
  }
  return Math.min(maxWidth, dx);
}

export function resolveSubPageSwipeBack(
  dx: number,
  velocityPxPerSec: number,
  containerWidth: number,
  isArabic = false
): boolean {
  const safeWidth = Math.max(240, containerWidth);
  const distanceThreshold = Math.min(20, Math.max(12, safeWidth * 0.05));
  if (isArabic) {
    const absDx = Math.abs(dx);
    const absVx = Math.abs(velocityPxPerSec);
    return absDx >= distanceThreshold || (absDx >= 7 && absVx >= 100);
  }
  const crossedDistance = dx >= distanceThreshold;
  const fastFlick = dx >= 7 && velocityPxPerSec >= 100;
  return crossedDistance || fastFlick;
}
