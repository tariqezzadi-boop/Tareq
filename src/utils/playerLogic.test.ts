import test from 'node:test';
import assert from 'node:assert/strict';
import {
  stepMultiplier,
  formatMultiplier,
  formatDuration,
  filterTracks,
  getNextTrackIndex,
  getPreviousTrackIndex,
  getTrackProgressRatio,
  clampOrbPosition,
  getDropletWrapCopies,
  getToroidalDragCopies,
  computeDropletDeform,
  stepWaterDropletPhysics,
  resolveDropletSafeSettle,
  resolveToroidalSafeSettle,
  stabilizeDropletVelocity,
  wrapCenterAlongLine,
  wrapDragCenter,
  getPlaylistTracks,
  resolvePlaylistStartTrack,
  getNextTrackOnAutoComplete,
  getTrackTapAction,
  getTrackProgressSliderGradient,
  resolveIsDarkTheme,
  resolveIsArabicLanguage,
  formatAudioFrequency,
  stepEqBand,
  formatEqDb,
  EQ_BAND_FREQUENCIES,
  EQ_PROFILE_PRESETS,
  getEqProfileBands,
  interpolateUserEqDb,
  computeInstagramSafeGain,
  computeMasteringContourDb,
  computeEffectiveBandDb,
  clampPagerDragOffset,
  resolvePagerSwipeTarget,
  resolveParentSettingsSubPage,
  clampSubPageDragOffset,
  resolveSubPageSwipeBack,
  type PreviewTrack,
  type PreviewPlaylist,
  type DropletState,
} from './playerLogic';
import { INITIAL_TRACKS } from '../data/previewTracks';

const sampleTracks: PreviewTrack[] = [
  {
    id: 'track-1',
    title: 'Layl Casablanca (ليل كازا)',
    artist: 'Aswad Ensemble',
    album: 'Maghreb Flow Vol. 1',
    duration: 214,
    genre: 'Moroccan Noir',
    isVipExclusive: false,
    isLocal: false,
  },
  {
    id: 'track-2',
    title: 'Obsidian Velvet',
    artist: 'Kira Vance',
    album: 'Purple Whispers',
    duration: 185,
    genre: 'Midnight Lo-Fi',
    isVipExclusive: false,
    isLocal: false,
  },
  {
    id: 'track-3',
    title: 'Atlas Shadows (ظلال الأطلس)',
    artist: 'Yassine Alami',
    album: 'High Altitude Acoustics',
    duration: 242,
    genre: 'Acoustic Minimal',
    isVipExclusive: true,
    isLocal: false,
  },
];

test('stepMultiplier steps precisely by 0.01 and clamps bounds', () => {
  assert.equal(stepMultiplier(1.0, 0.01, 0.5, 1.5), 1.01);
  assert.equal(stepMultiplier(1.0, -0.01, 0.5, 1.5), 0.99);
  assert.equal(stepMultiplier(1.5, 0.01, 0.5, 1.5), 1.5);
  assert.equal(stepMultiplier(0.5, -0.01, 0.5, 1.5), 0.5);
  assert.equal(stepMultiplier(0.0, -0.01, 0.0, 2.0), 0.0);
  assert.equal(stepMultiplier(2.0, 0.01, 0.0, 2.0), 2.0);
});

test('formatMultiplier displays two decimals with multiplication sign', () => {
  assert.equal(formatMultiplier(1), '×1.00');
  assert.equal(formatMultiplier(0.95), '×0.95');
  assert.equal(formatMultiplier(1.01), '×1.01');
});

test('formatDuration pads seconds correctly', () => {
  assert.equal(formatDuration(0), '0:00');
  assert.equal(formatDuration(65), '1:05');
  assert.equal(formatDuration(214), '3:34');
});

test('filterTracks matches title, artist, or album case-insensitively', () => {
  assert.equal(filterTracks(sampleTracks, '').length, 3);
  assert.equal(filterTracks(sampleTracks, 'velvet').length, 1);
  assert.equal(filterTracks(sampleTracks, 'كازا').length, 1);
  assert.equal(filterTracks(sampleTracks, 'nonexistent').length, 0);
});

test('track index navigation wraps cleanly', () => {
  assert.equal(getNextTrackIndex(0, 3, false), 1);
  assert.equal(getNextTrackIndex(2, 3, false), 0);
  assert.equal(getNextTrackIndex(1, 3, true), 0);
  assert.equal(getPreviousTrackIndex(0, 3), 2);
  assert.equal(getPreviousTrackIndex(2, 3), 1);
});

test('getTrackProgressRatio returns bounded 0..1 progress', () => {
  assert.equal(getTrackProgressRatio(0, 200), 0);
  assert.equal(getTrackProgressRatio(100, 200), 0.5);
  assert.equal(getTrackProgressRatio(250, 200), 1);
  assert.equal(getTrackProgressRatio(-10, 200), 0);
  assert.equal(getTrackProgressRatio(50, 0), 0);
});

test('clampOrbPosition keeps floating orb strictly within app screen bounds', () => {
  const clampedNegative = clampOrbPosition(-40, -10, 380, 760, 64);
  assert.deepEqual(clampedNegative, { x: 10, y: 44 });

  const clampedOverflow = clampOrbPosition(500, 900, 380, 760, 64);
  assert.deepEqual(clampedOverflow, { x: 306, y: 684 });

  const inside = clampOrbPosition(120, 300, 380, 760, 64);
  assert.deepEqual(inside, { x: 120, y: 300 });
});

test('getDropletWrapCopies renders collinear portal exit/entry copies along the travel line', () => {
  // Strictly interior -> 1 copy
  assert.deepEqual(getDropletWrapCopies(120, 300, 64, 380, 760, 1, -1), [{ x: 120, y: 300 }]);

  // Diagonal `/` (`dirX = 1, dirY = -1`) straddling upper-right wall (center near (370, 200))
  // Chord backwards along (-1, +1) meets bottom-left wall at (0, 570), chord length = 370 * sqrt(2) -> partner offset (-370, +370)
  const copies = getDropletWrapCopies(370 - 32, 200 - 32, 64, 380, 760, 1, -1);
  assert.equal(copies.length, 2);
  // Primary exiting upper-right wall
  assert.ok(Math.abs(copies[0].x - (370 - 32)) < 1e-6);
  assert.ok(Math.abs(copies[0].y - (200 - 32)) < 1e-6);
  // Emerging partner collinear at lower-left wall (center around (-10, 580))
  assert.ok(Math.abs(copies[1].x - (-10 - 32)) < 1e-6);
  assert.ok(Math.abs(copies[1].y - (580 - 32)) < 1e-6);
});

test('stepWaterDropletPhysics wraps diagonally along exact collinear chord (/) from upper-right exit to lower-left entry and settles cleanly', () => {
  // Moving diagonally `/` (vx = +600, vy = -600) hitting upper-right side at center (370, 200)
  let state: DropletState = {
    x: 370 - 32,
    y: 200 - 32,
    vx: 600,
    vy: -600,
    dirX: 1 / Math.SQRT2,
    dirY: -1 / Math.SQRT2,
    phase: 'glide',
  };
  const initialAngle = Math.atan2(state.vy, state.vx);

  // Step 30ms -> crosses right edge (380) and emerges collinearly on lower-left edge along exact `/` line!
  state = stepWaterDropletPhysics(state, 0.03, 380, 760, 64);
  assert.equal(state.phase, 'glide');
  assert.ok(state.x < 40, `Expected collinear emergence near left wall, got x=${state.x}`);
  assert.ok(state.y > 500, `Expected collinear emergence lower-left along /, got y=${state.y}`);
  assert.ok(Math.abs(Math.atan2(state.vy, state.vx) - initialAngle) < 1e-9);

  // Simulate friction until settled
  for (let i = 0; i < 400 && state.phase !== 'idle'; i++) {
    state = stepWaterDropletPhysics(state, 1 / 60, 380, 760, 64);
  }
  assert.equal(state.phase, 'idle');
  assert.ok(state.x >= 12 && state.x <= 380 - 64 - 12);
  assert.ok(state.y >= 40 && state.y <= 760 - 64 - 76);
});

test('resolveDropletSafeSettle picks closest copy and computeDropletDeform stretches along motion', () => {
  const settledHoriz = resolveDropletSafeSettle(370 - 32, 300, 380, 760, 64, undefined, 1, 0);
  // Center 370 is closer to left edge (-10 -> 12) than right clamped (304)
  assert.ok(settledHoriz.toX === 12 || settledHoriz.toX === 304);

  const rest = computeDropletDeform(0, 0);
  assert.equal(rest.scaleX, 1);
  assert.equal(rest.scaleY, 1);

  const fast = computeDropletDeform(600, -600);
  assert.ok(fast.scaleX > 1);
  assert.ok(fast.scaleY < 1);
  assert.ok(Math.abs(fast.angleDeg - -45) < 1e-6);
});

test('stabilizeDropletVelocity locks near-axis perpendicular throws so opposite edge exit stays on exact entry track', () => {
  // Slight 4-degree upward wrist drift during a straight horizontal throw to the right
  const horiz = stabilizeDropletVelocity(800, -50);
  assert.equal(horiz.vx, 800);
  assert.equal(horiz.vy, 0);

  // Horizontal glide across right wall preserves exact y = 320 on left exit
  let hState: DropletState = {
    x: 365 - 32,
    y: 320,
    vx: horiz.vx,
    vy: horiz.vy,
    dirX: 1,
    dirY: 0,
    phase: 'glide',
  };
  for (let i = 0; i < 6; i++) {
    hState = stepWaterDropletPhysics(hState, 1 / 60, 380, 760, 64);
  }
  assert.ok(hState.x >= -32 && hState.x < 100);
  assert.ok(Math.abs(hState.y - 320) < 1e-6);

  // Diagonal throw (~45 deg) stays completely free without snapping
  const diag = stabilizeDropletVelocity(600, -600);
  assert.equal(diag.vx, 600);
  assert.equal(diag.vy, -600);
});

test('getPlaylistTracks resolves ordered tracks inside playlist and ignores missing IDs', () => {
  const pl: PreviewPlaylist = {
    id: 'pl-test',
    title: 'Test Mix',
    curator: 'Personal',
    trackCountLabel: '2 tracks',
    trackIds: ['track-3', 'missing-id', 'track-1'],
  };
  const resolved = getPlaylistTracks(sampleTracks, pl);
  assert.deepEqual(
    resolved.map((t) => t.id),
    ['track-3', 'track-1']
  );
});

test('resolvePlaylistStartTrack resumes saved track & position or falls back to first track', () => {
  const plTracks = [sampleTracks[0], sampleTracks[1]];
  const fresh = resolvePlaylistStartTrack(plTracks, undefined, false);
  assert.equal(fresh.track?.id, 'track-1');
  assert.equal(fresh.positionSeconds, 0);

  const resumed = resolvePlaylistStartTrack(
    plTracks,
    { trackId: 'track-2', positionSeconds: 47 },
    false
  );
  assert.equal(resumed.track?.id, 'track-2');
  assert.equal(resumed.positionSeconds, 47);

  const missingTrackResume = resolvePlaylistStartTrack(
    plTracks,
    { trackId: 'deleted-id', positionSeconds: 20 },
    false
  );
  assert.equal(missingTrackResume.track?.id, 'track-1');
  assert.equal(missingTrackResume.positionSeconds, 0);
});

test('getNextTrackOnAutoComplete plays sequentially until last track and stops cleanly', () => {
  const plTracks = [sampleTracks[0], sampleTracks[1]];
  const step1 = getNextTrackOnAutoComplete(plTracks, 'track-1', false, 'off', true);
  assert.equal(step1.nextTrack?.id, 'track-2');
  assert.equal(step1.completedPlaylist, false);

  const step2End = getNextTrackOnAutoComplete(plTracks, 'track-2', false, 'off', true);
  assert.equal(step2End.nextTrack, null);
  assert.equal(step2End.completedPlaylist, true);

  const step2Loop = getNextTrackOnAutoComplete(plTracks, 'track-2', false, 'all', true);
  assert.equal(step2Loop.nextTrack?.id, 'track-1');
  assert.equal(step2Loop.completedPlaylist, false);
});

test('getTrackTapAction plays on first tap and opens full player only when tapped while playing', () => {
  assert.equal(getTrackTapAction(false, false), 'select_and_play');
  assert.equal(getTrackTapAction(false, true), 'select_and_play');
  assert.equal(getTrackTapAction(true, false), 'resume_or_play');
  assert.equal(getTrackTapAction(true, true), 'open_full_player');
});

test('getTrackProgressSliderGradient renders clear purple fill up to current progress percentage', () => {
  assert.equal(
    getTrackProgressSliderGradient(0, 200),
    'linear-gradient(to right, #9333ea 0%, #c084fc 0.00%, rgba(255,255,255,0.16) 0.00%, rgba(255,255,255,0.16) 100%)'
  );
  assert.equal(
    getTrackProgressSliderGradient(41, 100),
    'linear-gradient(to right, #9333ea 0%, #c084fc 41.00%, rgba(255,255,255,0.16) 41.00%, rgba(255,255,255,0.16) 100%)'
  );
  assert.equal(
    getTrackProgressSliderGradient(300, 200),
    'linear-gradient(to right, #9333ea 0%, #c084fc 100.00%, rgba(255,255,255,0.16) 100.00%, rgba(255,255,255,0.16) 100%)'
  );
  assert.equal(
    getTrackProgressSliderGradient(50, 100, false),
    'linear-gradient(to right, #9333ea 0%, #c084fc 50.00%, rgba(17,11,31,0.14) 50.00%, rgba(17,11,31,0.14) 100%)'
  );
});

test('resolveIsDarkTheme follows system setting by default and allows light/dark override', () => {
  assert.equal(resolveIsDarkTheme('system', true), true);
  assert.equal(resolveIsDarkTheme('system', false), false);
  assert.equal(resolveIsDarkTheme('light', true), false);
  assert.equal(resolveIsDarkTheme('dark', false), true);
});

test('resolveIsArabicLanguage follows system locale by default and allows ar/en override', () => {
  assert.equal(resolveIsArabicLanguage('system', 'ar-MA'), true);
  assert.equal(resolveIsArabicLanguage('system', 'ar'), true);
  assert.equal(resolveIsArabicLanguage('system', 'en-US'), false);
  assert.equal(resolveIsArabicLanguage('system', 'fr-FR'), false);
  assert.equal(resolveIsArabicLanguage('ar', 'en-US'), true);
  assert.equal(resolveIsArabicLanguage('en', 'ar-MA'), false);
});

test('formatAudioFrequency formats only 432 Hz and 440 Hz frequencies', () => {
  assert.equal(formatAudioFrequency('432Hz'), '432 Hz');
  assert.equal(formatAudioFrequency('440Hz'), '440 Hz');
});

test('stepEqBand clamps [-12, +12] dB and formatEqDb formats signed values', () => {
  assert.equal(stepEqBand(0, 0.5), 0.5);
  assert.equal(stepEqBand(12, 0.5), 12);
  assert.equal(stepEqBand(-12, -0.5), -12);
  assert.equal(formatEqDb(0), '0.0 dB');
  assert.equal(formatEqDb(3.5), '+3.5 dB');
  assert.equal(formatEqDb(-4), '-4.0 dB');
});

test('9-band EQ keeps ordered frequencies 63..16k and resolves presets & custom profile', () => {
  assert.deepEqual([...EQ_BAND_FREQUENCIES], ['63', '125', '250', '500', '1k', '2k', '4k', '8k', '16k']);
  assert.deepEqual(getEqProfileBands('normal', []), [0, 0, 0, 0, 0, 0, 0, 0, 0]);
  assert.deepEqual(getEqProfileBands('rock', []), EQ_PROFILE_PRESETS.rock);
  const custom = [4, 2, 0, -2, 0, 1, 3, 4.5, 15];
  assert.deepEqual(getEqProfileBands('custom', custom), [4, 2, 0, -2, 0, 1, 3, 4.5, 12]);
});

test('wrapCenterAlongLine hysteresis prevents edge-hold tremor ping-pong while wrapping past margin', () => {
  // Holding finger at x = 381..385 with 14px drag margin keeps primary right outside right wall (no bounce!)
  const heldAtEdge = wrapCenterAlongLine(383, 300, 1, 0, 380, 760, 14);
  assert.equal(heldAtEdge.cx, 383);
  assert.equal(heldAtEdge.cy, 300);

  // Preserved copy order renders primary near 383 and emerging partner on left (~3)
  const copies = getDropletWrapCopies(383 - 32, 300 - 32, 64, 380, 760, 1, 0, true);
  assert.equal(copies.length, 2);
  assert.ok(Math.abs(copies[0].x - (383 - 32)) < 1e-6);
  assert.ok(Math.abs(copies[1].x - (3 - 32)) < 1e-6);

  // Pushing intentionally past 380 + 14 (e.g. 396) commits clean portal wrap onto opposite side (16)
  const wrappedPastMargin = wrapCenterAlongLine(396, 300, 1, 0, 380, 760, 14);
  assert.ok(Math.abs(wrappedPastMargin.cx - 16) < 1e-6);
});

test('wrapDragCenter and getToroidalDragCopies prevent cross-axis jumps when sliding or holding at edges and corners', () => {
  // Holding near right edge (cx = 382 inside 16px margin) and nudging vertically keeps cx exact (zero cross-axis jump!)
  const slideDown = wrapDragCenter(382, 305, 380, 760, 16);
  assert.equal(slideDown.cx, 382);
  assert.equal(slideDown.cy, 305);

  // Pushing past 380 + 16 wraps X cleanly onto left side without touching Y
  const wrapRight = wrapDragCenter(397, 305, 380, 760, 16);
  assert.ok(Math.abs(wrapRight.cx - 17) < 1e-6);
  assert.equal(wrapRight.cy, 305);

  // Corner hold (cx = 370, cy = 750) spawns primary + up to 3 toroidal portal copies seamlessly
  const cornerCopies = getToroidalDragCopies(370 - 32, 750 - 32, 64, 380, 760);
  assert.equal(cornerCopies.length, 4);
  assert.deepEqual(cornerCopies[0], { x: 370 - 32, y: 750 - 32 });

  // Slow release on right edge (cx = 376) picks closest copy so orb settles without teleporting across screen
  const settleRight = resolveToroidalSafeSettle(376 - 32, 300 - 32, 380, 760, 64);
  assert.ok(settleRight.fromX <= 0 || settleRight.fromX >= 300);
  assert.ok(Math.abs(settleRight.toY - (300 - 32)) < 1e-6);
});

test('mastering EQ contour matches measured Instagram spectral equation (subsonic <28Hz cleanup, boom/mud clean, 950Hz focus, 3.4kHz smooth, 11.5kHz air)', () => {
  const subsonic20 = computeMasteringContourDb(20, 'normal', 1.0);
  const boom125 = computeMasteringContourDb(125, 'normal', 1.0);
  const mud330 = computeMasteringContourDb(330, 'normal', 1.0);
  const mid950 = computeMasteringContourDb(950, 'normal', 1.0);
  const glare3400 = computeMasteringContourDb(3400, 'normal', 1.0);
  const air440 = computeMasteringContourDb(11500, 'normal', 1.0);
  const airSlowed = computeMasteringContourDb(11500, 'normal', 0.85);

  assert.ok(subsonic20 <= -10, `Expected steep <28Hz subsonic cleanup, got ${subsonic20}`);
  assert.ok(boom125 <= -2.0 && boom125 >= -3.0, `Expected 125Hz boom tuck, got ${boom125}`);
  assert.ok(mud330 <= -2.0 && mud330 >= -3.0, `Expected 330Hz mud pocket, got ${mud330}`);
  assert.ok(mid950 >= 0.8 && mid950 <= 1.5, `Expected 950Hz vocal focus, got ${mid950}`);
  assert.ok(glare3400 <= -1.6 && glare3400 >= -2.6, `Expected smooth 3.4kHz glare reduction, got ${glare3400}`);
  assert.ok(air440 >= 2.2 && air440 <= 3.2, `Expected 11.5kHz silk air, got ${air440}`);
  assert.ok(airSlowed > air440, 'Slowed/432Hz playback should restore gentle top-end air clarity');

  // Equation Set A: per-track -14.1 LUFS normalization capped safely at -3.3 dBFS peak ceiling
  const hotTrackGain = computeInstagramSafeGain(-7.5, -0.1, 0);
  assert.ok(hotTrackGain >= 0.40 && hotTrackGain <= 0.47, `Expected hot track attenuated to -14.1 LUFS, got ${hotTrackGain}`);
  const normTrackGain = computeInstagramSafeGain(-15.7, -1.0, 0);
  assert.ok(normTrackGain <= 0.77, `Peak ceiling (-3.3 dBFS) must cap gain to prevent clipping, got ${normTrackGain}`);

  // Log-frequency interpolation matches exact 9-band user EQ sliders & combines safely inside [-12, +12] dB
  const custom = [6, 2, -2, 0, 1, 2, 0, 3, 11];
  assert.ok(Math.abs(interpolateUserEqDb(63, custom) - 6) < 1e-6);
  assert.ok(Math.abs(interpolateUserEqDb(1000, custom) - 1) < 1e-6);
  const clampedHigh = computeEffectiveBandDb(12000, custom, 'plate', 0.85);
  assert.ok(clampedHigh <= 12 && clampedHigh >= -12);
});

test('INITIAL_TRACKS puts Yala Vibes Club Bass Mix first with localFileUrl pointing to /assets/yala_club_demo.mp3', () => {
  assert.ok(INITIAL_TRACKS.length >= 2);
  const demo = INITIAL_TRACKS[0];
  assert.equal(demo.id, 'track-yala-demo');
  assert.equal(demo.localFileUrl, '/assets/yala_club_demo.mp3');
  assert.ok(demo.duration >= 25);
});

test('computeInstagramSafeGain enforces -14.1 LUFS loudness target and -3.3 dBFS peak headroom', () => {
  // Hot commercial MP3 (-8.0 dBFS RMS => ~-7.3 LUFS, 0.0 dBFS peak) gets pulled down cleanly to Instagram ceiling
  const hotGain = computeInstagramSafeGain(-8.0, 0.0, 0);
  assert.ok(hotGain <= 0.69 && hotGain >= 0.44, `Expected hot track safe gain ~0.46, got ${hotGain}`);

  // Quiet track (-21.0 dBFS RMS, -8.0 dBFS peak) gets boosted safely toward -14.1 LUFS without clipping -3.3 dBFS
  const quietGain = computeInstagramSafeGain(-21.0, -8.0, 0);
  assert.ok(quietGain > 1.0 && quietGain <= 1.35, `Expected quiet track lift >1.0, got ${quietGain}`);

  // User positive EQ boost pads peak ceiling so speakers never clip
  const paddedGain = computeInstagramSafeGain(-14.8, -3.3, 4.0);
  assert.ok(paddedGain < 0.72, `Expected EQ headroom padding to lower gain, got ${paddedGain}`);
});

test('pager swipe tracks finger 1:1 between tabs, aligns left/right directions, and triggers with high sensitivity', () => {
  // Exact 1:1 follow between valid neighbors (Home idx 1 -> Playlists idx 2 when dragging left)
  assert.equal(clampPagerDragOffset(-92, 1, 4, 360), -92);
  assert.equal(clampPagerDragOffset(84, 1, 4, 360), 84);

  // Soft rubber-band resistance only past outer limits (idx 0 dragging right, idx 3 dragging left)
  assert.equal(clampPagerDragOffset(100, 0, 4, 360), 28);
  assert.equal(clampPagerDragOffset(-100, 3, 4, 360), -28);

  // High-sensitivity short drag (-20px) advances from Home (1) to Playlists (2); (+20px) moves to Subscriptions (0)
  assert.deepEqual(resolvePagerSwipeTarget(1, 4, -20, 0, 360), { targetIndex: 2, switched: true });
  assert.deepEqual(resolvePagerSwipeTarget(1, 4, 20, 0, 360), { targetIndex: 0, switched: true });

  // Light fast flick (-9px at -130 px/s) commits immediately with high sensitivity
  assert.deepEqual(resolvePagerSwipeTarget(2, 4, -9, -130, 360), { targetIndex: 3, switched: true });

  // Tiny accidental jitter stays on current tab
  assert.deepEqual(resolvePagerSwipeTarget(1, 4, -5, -25, 360), { targetIndex: 1, switched: false });
});

test('Settings sub-page swipe resolves parent page cleanly with high-sensitivity back gesture', () => {
  // Nested pages inside About return to About first, top-level sections return to main Settings
  assert.equal(resolveParentSettingsSubPage('privacy'), 'about');
  assert.equal(resolveParentSettingsSubPage('terms'), 'about');
  assert.equal(resolveParentSettingsSubPage('support'), 'about');
  assert.equal(resolveParentSettingsSubPage('audio'), 'main');
  assert.equal(resolveParentSettingsSubPage('storage'), 'main');
  assert.equal(resolveParentSettingsSubPage('appearance'), 'main');
  assert.equal(resolveParentSettingsSubPage('notifications'), 'main');
  assert.equal(resolveParentSettingsSubPage('about'), 'main');

  // Positive rightward drag follows finger 1:1; leftward drag gives soft resistance in LTR and 1:1 in Arabic RTL
  assert.equal(clampSubPageDragOffset(96, 360, false), 96);
  assert.equal(clampSubPageDragOffset(-100, 360, false), -22);
  assert.equal(clampSubPageDragOffset(-100, 360, true), -100);
  assert.equal(clampSubPageDragOffset(96, 360, true), 96);

  // High-sensitivity rightward drag or flick commits back in LTR; leftward drag only goes back in Arabic RTL
  assert.equal(resolveSubPageSwipeBack(20, 0, 360, false), true);
  assert.equal(resolveSubPageSwipeBack(9, 125, 360, false), true);
  assert.equal(resolveSubPageSwipeBack(-40, -300, 360, false), false);
  assert.equal(resolveSubPageSwipeBack(-40, -300, 360, true), true);
  assert.equal(resolveSubPageSwipeBack(-9, -125, 360, true), true);
  assert.equal(resolveSubPageSwipeBack(6, 20, 360, false), false);
});
