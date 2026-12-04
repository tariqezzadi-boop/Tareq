import React, { useEffect, useLayoutEffect, useRef, useState } from 'react';
import viorikLogoUrl from '../assets/images/viorik_droplet_logo.png';

const DropletNotifIcon: React.FC<{ className?: string }> = ({ className = 'w-3.5 h-3.5' }) => (
  <svg
    viewBox="0 0 24 24"
    fill="currentColor"
    aria-hidden="true"
    className={className}
  >
    <path
      fillRule="evenodd"
      clipRule="evenodd"
      d="M12 2.1C12 2.1 18.6 9.4 18.6 14.3C18.6 18.25 15.65 21.6 12 21.6C8.35 21.6 5.4 18.25 5.4 14.3C5.4 9.4 12 2.1 12 2.1ZM9.55 11.65C8.45 12.75 7.9 13.95 8.1 15.35C8.22 16.18 8.72 16.95 9.42 17.22C9.82 17.36 10.12 16.96 9.9 16.56C9.45 15.76 9.3 14.95 9.45 14.1C9.6 13.25 10 12.48 10.25 12.08C10.45 11.72 9.92 11.28 9.55 11.65Z"
    />
  </svg>
);
import {
  ArrowLeft,
  Bell,
  ChevronDown,
  ChevronRight,
  ExternalLink,
  FileText,
  Heart,
  Home,
  Info,
  ListMusic,
  Lock,
  Minus,
  Moon,
  Music,
  Pause,
  Play,
  Plus,
  Repeat,
  Repeat1,
  Search,
  Settings,
  Shield,
  Shuffle,
  SkipBack,
  SkipForward,
  Sparkles,
  Square,
  Trash2,
  Upload,
  Volume2,
  Wifi,
  X,
} from 'lucide-react';
import {
  AudioQuality,
  DropletState,
  EQ_BAND_FREQUENCIES,
  EqProfileId,
  EqualizerPreset,
  LanguagePreference,
  PreviewPlaylist,
  PreviewTrack,
  RepeatMode,
  ThemePreference,
  SettingsSubPageId,
  clampOrbPosition,
  clampPagerDragOffset,
  clampSubPageDragOffset,
  computeDropletDeform,
  filterTracks,
  formatAudioFrequency,
  formatDuration,
  formatEqDb,
  formatMultiplier,
  getDropletWrapCopies,
  getPlaylistTracks,
  getTrackProgressRatio,
  getTrackProgressSliderGradient,
  getTrackTapAction,
  resolvePagerSwipeTarget,
  resolveParentSettingsSubPage,
  resolveSubPageSwipeBack,
  stabilizeDropletVelocity,
  stepEqBand,
  stepMultiplier,
  stepWaterDropletPhysics,
} from '../utils/playerLogic';

export type PhoneTab = 'subscriptions' | 'home' | 'playlists' | 'settings';
type SettingsSubPage = SettingsSubPageId;

interface PhonePreviewProps {
  tracks: PreviewTrack[];
  playlists: PreviewPlaylist[];
  currentTrack: PreviewTrack | null;
  isPlaying: boolean;
  currentTime: number;
  duration: number;
  isShuffle: boolean;
  repeatMode: RepeatMode;
  isLiked: boolean;
  isVip: boolean;
  isDark: boolean;
  isArabic: boolean;
  themePreference: ThemePreference;
  languagePreference: LanguagePreference;
  audioQuality: AudioQuality;
  equalizerPreset: EqualizerPreset;
  eqProfile: EqProfileId;
  eqBands: number[];
  speedRate: number;
  reverbMultiplier: number;
  sleepTimerMin: number | null;
  isScreenLocked: boolean;
  activePlaylistId: string | null;
  onToggleScreenLock: () => void;
  onChangeThemePreference: (pref: ThemePreference) => void;
  onChangeLanguagePreference: (pref: LanguagePreference) => void;
  onSelectTrack: (track: PreviewTrack) => void;
  onSelectTrackFromPlaylist: (track: PreviewTrack, playlistId: string) => void;
  onPlayPause: () => void;
  onStop: () => void;
  onNext: () => void;
  onPrevious: () => void;
  onSeek: (sec: number) => void;
  onToggleShuffle: () => void;
  onToggleRepeat: () => void;
  onToggleLike: () => void;
  onSubscribeVip: () => void;
  onCancelVip: () => void;
  onCreatePlaylist: (title: string) => void;
  onTogglePlaylistPlayPause: (playlist: PreviewPlaylist) => void;
  onToggleTrackInPlaylist: (playlistId: string, trackId: string) => void;
  onChangeQuality: (q: AudioQuality) => void;
  onChangeEqualizer: (eq: EqualizerPreset) => void;
  onSelectEqProfile: (profile: EqProfileId) => void;
  onChangeEqBand: (index: number, value: number) => void;
  onResetEqBands: () => void;
  onChangeSpeed: (speed: number) => void;
  onChangeReverb: (rev: number) => void;
  onChangeSleepTimer: (mins: number | null) => void;
  isMasteringBypass?: boolean;
  onToggleMasteringBypass?: () => void;
  onImportAudioFiles?: (files: FileList) => void;
}

export const PhonePreview: React.FC<PhonePreviewProps> = ({
  tracks,
  playlists,
  currentTrack,
  isPlaying,
  currentTime,
  duration,
  isShuffle,
  repeatMode,
  isLiked,
  isVip,
  isDark,
  isArabic,
  themePreference,
  languagePreference,
  audioQuality,
  equalizerPreset,
  eqProfile,
  eqBands,
  speedRate,
  reverbMultiplier,
  sleepTimerMin,
  isScreenLocked,
  activePlaylistId,
  onToggleScreenLock,
  onChangeThemePreference,
  onChangeLanguagePreference,
  onSelectTrack,
  onSelectTrackFromPlaylist,
  onPlayPause,
  onStop,
  onNext,
  onPrevious,
  onSeek,
  onToggleShuffle,
  onToggleRepeat,
  onToggleLike,
  onSubscribeVip,
  onCancelVip,
  onCreatePlaylist,
  onTogglePlaylistPlayPause,
  onToggleTrackInPlaylist,
  onChangeQuality,
  onChangeEqualizer,
  onSelectEqProfile,
  onChangeEqBand,
  onResetEqBands,
  onChangeSpeed,
  onChangeReverb,
  onChangeSleepTimer,
  isMasteringBypass = false,
  onToggleMasteringBypass,
  onImportAudioFiles,
}) => {
  const [activeTab, setActiveTab] = useState<PhoneTab>('home');
  const [settingsSubPage, setSettingsSubPage] = useState<SettingsSubPage>('main');
  const [isFullPlayerOpen, setIsFullPlayerOpen] = useState(false);
  const [isSearchOpen, setIsSearchOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');
  const searchContainerRef = useRef<HTMLDivElement | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  const audioUploadInputRef = useRef<HTMLInputElement | null>(null);
  const [isNotificationShadeOpen, setIsNotificationShadeOpen] = useState(false);
  const [hasActivatedTrack, setHasActivatedTrack] = useState(false);
  const [splashPhase, setSplashPhase] = useState<'visible' | 'fading' | 'hidden'>('visible');
  const splashTimersRef = useRef<number[]>([]);
  const orbTapTimerRef = useRef<number | null>(null);
  const lastOrbTapAtRef = useRef(0);

  const triggerSplashSequence = (durationMs = 1550) => {
    for (const id of splashTimersRef.current) {
      window.clearTimeout(id);
    }
    splashTimersRef.current = [];
    setSplashPhase('visible');
    const fadeTimer = window.setTimeout(() => setSplashPhase('fading'), durationMs);
    const hideTimer = window.setTimeout(() => setSplashPhase('hidden'), durationMs + 300);
    splashTimersRef.current.push(fadeTimer, hideTimer);
  };

  useEffect(() => {
    // Enter immediately after initial browser paint settles (replay shows full sequence)
    triggerSplashSequence(650);
    return () => {
      for (const id of splashTimersRef.current) {
        window.clearTimeout(id);
      }
      if (orbTapTimerRef.current !== null) {
        window.clearTimeout(orbTapTimerRef.current);
        orbTapTimerRef.current = null;
      }
    };
  }, []);

  useEffect(() => {
    if (isPlaying) {
      setHasActivatedTrack(true);
    }
  }, [isPlaying]);

  // Playlists state
  const [isNewPlaylistOpen, setIsNewPlaylistOpen] = useState(false);
  const [newPlaylistTitle, setNewPlaylistTitle] = useState('');
  const [selectedPlaylistId, setSelectedPlaylistId] = useState<string | null>(null);
  const [isAddToPlaylistOpen, setIsAddToPlaylistOpen] = useState(false);

  // Settings local interactive state
  const [dataSaver, setDataSaver] = useState(false);
  const [cacheCleared, setCacheCleared] = useState(false);
  const [newReleasesAlert, setNewReleasesAlert] = useState(true);
  const [privacyActivity, setPrivacyActivity] = useState(false);
  const [supportSubject, setSupportSubject] = useState('');
  const [supportMessage, setSupportMessage] = useState('');
  const [supportSent, setSupportSent] = useState(false);

  const phoneFrameRef = useRef<HTMLDivElement | null>(null);
  const orbArenaRef = useRef<HTMLDivElement | null>(null);
  const orbPrimaryRef = useRef<HTMLDivElement | null>(null);
  const orbMirrorRefs = useRef<Array<HTMLDivElement | null>>([null, null, null]);
  const orbSize = 64;
  const orbRestInsets = { top: 6, right: 8, bottom: 6, left: 8 };
  const [orbPos, setOrbPos] = useState<{ x: number; y: number } | null>(null);
  const dropletRef = useRef<DropletState>({
    x: 0,
    y: 0,
    vx: 0,
    vy: 0,
    dirX: 1,
    dirY: 0,
    phase: 'idle',
  });
  const dropletRafRef = useRef<number | null>(null);
  const dragRef = useRef<{
    active: boolean;
    pointerId: number;
    startX: number;
    startY: number;
    prevClientX: number;
    prevClientY: number;
    lastX: number;
    lastY: number;
    lastTime: number;
    lastMotionAt: number;
    vx: number;
    vy: number;
    dirX: number;
    dirY: number;
    accumDx: number;
    accumDy: number;
    hasVel: boolean;
    moved: boolean;
  } | null>(null);

  const pagerViewportRef = useRef<HTMLDivElement | null>(null);
  const suppressClickAfterSwipeRef = useRef(false);
  const tabSwipeRef = useRef<{
    active: boolean;
    pointerId: number;
    startX: number;
    startY: number;
    lastX: number;
    lastTime: number;
    vx: number;
    lockedAxis: 'none' | 'x' | 'y';
  } | null>(null);
  const [tabSwipeOffsetX, setTabSwipeOffsetX] = useState(0);
  const [isTabSwiping, setIsTabSwiping] = useState(false);
  const [settingsSubSwipeX, setSettingsSubSwipeX] = useState(0);
  const [isSettingsSubSwiping, setIsSettingsSubSwiping] = useState(false);
  const [settingsSubSettling, setSettingsSubSettling] = useState<'none' | 'cancel-right' | 'cancel-left' | 'pop-right' | 'pop-left'>('none');
  const settingsSubDragDirRef = useRef<1 | -1>(1);
  const settingsSubTimerRef = useRef<number | null>(null);
  const eqBandDragRef = useRef<{
    pointerId: number;
    startX: number;
    startY: number;
    committedVertical: boolean;
    aborted: boolean;
  } | null>(null);
  const fullPlayerDragRef = useRef<{
    active: boolean;
    pointerId: number;
    startX: number;
    startY: number;
    lastY: number;
    lastTime: number;
    vy: number;
    verticalLocked: boolean;
  } | null>(null);
  const fullPlayerRafRef = useRef<number | null>(null);
  const fullPlayerProgressRef = useRef(0);
  const fullPlayerBackdropRef = useRef<HTMLDivElement | null>(null);
  const fullPlayerModalRef = useRef<HTMLDivElement | null>(null);
  const fullPlayerRimSvgRef = useRef<SVGSVGElement | null>(null);
  const fullPlayerRimGlowRef = useRef<SVGCircleElement | null>(null);
  const fullPlayerRimCoreRef = useRef<SVGCircleElement | null>(null);
  const fullPlayerRimWaveRef = useRef<SVGCircleElement | null>(null);
  const fullPlayerOriginRef = useRef<{ x: number; y: number }>({ x: 316, y: 596 });
  const [isFullPlayerDragging, setIsFullPlayerDragging] = useState(false);
  const [fullPlayerOrigin, setFullPlayerOrigin] = useState<{ x: number; y: number } | null>(null);
  const [trackTapRipple, setTrackTapRipple] = useState<{
    key: number;
    trackId: string;
    x: number;
    y: number;
  } | null>(null);
  const coverSwipeRef = useRef<{
    active: boolean;
    pointerId: number;
    startX: number;
    lastX: number;
    lastTime: number;
    vx: number;
  } | null>(null);
  const [coverSwipeOffsetX, setCoverSwipeOffsetX] = useState(0);

  const applyFullPlayerDom = (progress: number) => {
    const frameW = phoneFrameRef.current?.clientWidth || 360;
    const frameH = phoneFrameRef.current?.clientHeight || 720;
    const ox = fullPlayerOriginRef.current.x;
    const oy = fullPlayerOriginRef.current.y;
    const maxR = Math.hypot(Math.max(ox, frameW - ox), Math.max(oy, frameH - oy)) + 16;
    const clampedP = Math.max(0, Math.min(1, progress));
    const radius = 20 + (maxR - 20) * clampedP;
    const edgeIntensity =
      (1 - Math.max(0, Math.min(1, (clampedP - 0.84) / 0.16))) *
      Math.max(0, Math.min(1, clampedP / 0.08));

    if (fullPlayerBackdropRef.current) {
      fullPlayerBackdropRef.current.style.opacity = (0.14 * clampedP).toFixed(4);
    }
    if (fullPlayerModalRef.current) {
      fullPlayerModalRef.current.style.clipPath = `circle(${radius.toFixed(1)}px at ${ox.toFixed(1)}px ${oy.toFixed(1)}px)`;
    }
    if (fullPlayerRimSvgRef.current) {
      fullPlayerRimSvgRef.current.style.opacity = edgeIntensity > 0.01 ? '1' : '0';
    }
    if (fullPlayerRimGlowRef.current) {
      fullPlayerRimGlowRef.current.setAttribute('r', radius.toFixed(1));
      fullPlayerRimGlowRef.current.setAttribute('stroke-opacity', (0.32 * edgeIntensity).toFixed(3));
    }
    if (fullPlayerRimCoreRef.current) {
      fullPlayerRimCoreRef.current.setAttribute('r', radius.toFixed(1));
      fullPlayerRimCoreRef.current.setAttribute('stroke-opacity', (0.85 * edgeIntensity).toFixed(3));
    }
    if (fullPlayerRimWaveRef.current) {
      const waveR = radius + 10 + (1 - clampedP) * 18;
      fullPlayerRimWaveRef.current.setAttribute('r', waveR.toFixed(1));
      fullPlayerRimWaveRef.current.setAttribute('stroke-opacity', (0.42 * edgeIntensity).toFixed(3));
    }
  };

  useLayoutEffect(() => {
    if (isFullPlayerOpen) {
      applyFullPlayerDom(fullPlayerProgressRef.current);
    }
  }, [isFullPlayerOpen, fullPlayerOrigin]);

  const stopFullPlayerAnim = () => {
    if (fullPlayerRafRef.current !== null) {
      cancelAnimationFrame(fullPlayerRafRef.current);
      fullPlayerRafRef.current = null;
    }
  };

  const animateFullPlayerTo = (
    target: number,
    durationMs: number,
    onDone?: () => void
  ) => {
    stopFullPlayerAnim();
    const startVal = fullPlayerProgressRef.current;
    const startTs = performance.now();
    const tick = (now: number) => {
      const elapsed = now - startTs;
      const u = durationMs <= 0 ? 1 : Math.min(1, elapsed / durationMs);
      const eased = 1 - Math.pow(1 - u, 4);
      const next = startVal + (target - startVal) * eased;
      fullPlayerProgressRef.current = next;
      applyFullPlayerDom(next);
      if (u < 1) {
        fullPlayerRafRef.current = requestAnimationFrame(tick);
      } else {
        fullPlayerRafRef.current = null;
        onDone?.();
      }
    };
    fullPlayerRafRef.current = requestAnimationFrame(tick);
  };

  const resolveOrbFrameCenter = () => {
    const frame = phoneFrameRef.current;
    const frameW = frame?.clientWidth || 360;
    const frameH = frame?.clientHeight || 720;
    const pos = orbPos ?? {
      x: Math.max(8, frameW - orbSize - 18),
      y: Math.max(8, frameH - 124 - orbSize - 12),
    };
    return {
      x: Math.max(0, Math.min(frameW, 4 + pos.x + orbSize / 2)),
      y: Math.max(0, Math.min(frameH, 40 + pos.y + orbSize / 2)),
    };
  };

  const openFullPlayerAt = (clientX?: number, clientY?: number) => {
    const frame = phoneFrameRef.current;
    let origin = resolveOrbFrameCenter();
    if (frame && clientX !== undefined && clientY !== undefined) {
      const rect = frame.getBoundingClientRect();
      origin = {
        x: Math.max(0, Math.min(rect.width, clientX - rect.left)),
        y: Math.max(0, Math.min(rect.height, clientY - rect.top)),
      };
    }
    fullPlayerOriginRef.current = origin;
    setFullPlayerOrigin(origin);
    fullPlayerProgressRef.current = 0.02;
    setIsFullPlayerOpen(true);
    stopFullPlayerAnim();
    fullPlayerRafRef.current = requestAnimationFrame(() => {
      animateFullPlayerTo(1, 260);
    });
  };

  const closeFullPlayerToOrigin = (fromProgress?: number) => {
    const start = fromProgress ?? fullPlayerProgressRef.current;
    fullPlayerProgressRef.current = start;
    const duration = Math.max(95, Math.round(210 * start));
    animateFullPlayerTo(0, duration, () => {
      fullPlayerProgressRef.current = 0;
      setIsFullPlayerOpen(false);
    });
  };

  const triggerTrackTapRipple = (
    trackId: string,
    e: React.MouseEvent<HTMLElement>
  ) => {
    const rect = e.currentTarget.getBoundingClientRect();
    const x = Math.max(0, Math.min(rect.width, e.clientX - rect.left));
    const y = Math.max(0, Math.min(rect.height, e.clientY - rect.top));
    setTrackTapRipple({ key: Date.now() + Math.random(), trackId, x, y });
  };

  const TAB_ORDER: PhoneTab[] = ['subscriptions', 'home', 'playlists', 'settings'];
  const activeTabIndex = Math.max(0, TAB_ORDER.indexOf(activeTab));

  const filteredTracks = filterTracks(tracks, searchQuery);
  const safeDuration = duration > 0 ? duration : 1;
  const clampedTime = Math.min(currentTime, safeDuration);
  const progressRatio = getTrackProgressRatio(clampedTime, safeDuration);
  const ringRadius = 29;
  const ringCircumference = 2 * Math.PI * ringRadius;
  const ringDashOffset = ringCircumference * (1 - progressRatio);

  const applyDropletDom = (state: DropletState) => {
    const arena = orbArenaRef.current;
    const primary = orbPrimaryRef.current;
    if (!arena || !primary) return;
    const w = arena.clientWidth;
    const h = arena.clientHeight;
    if (w <= 0 || h <= 0) return;

    const dirX = Math.hypot(state.vx, state.vy) > 1e-4 ? state.vx : state.dirX;
    const dirY = Math.hypot(state.vx, state.vy) > 1e-4 ? state.vy : state.dirY;
    const copies =
      state.phase === 'glide'
        ? getDropletWrapCopies(state.x, state.y, orbSize, w, h, dirX, dirY)
        : [{ x: state.x, y: state.y }];
    const deform = computeDropletDeform(state.vx, state.vy);
    const stretchTransform =
      deform.stretch > 0
        ? ` rotate(${deform.angleDeg.toFixed(2)}deg) scale(${deform.scaleX.toFixed(3)}, ${deform.scaleY.toFixed(3)}) rotate(${(-deform.angleDeg).toFixed(2)}deg)`
        : '';

    const c0 = copies[0];
    primary.style.transform = `translate3d(${c0.x.toFixed(2)}px, ${c0.y.toFixed(2)}px, 0)${stretchTransform}`;
    primary.dataset.orbX = c0.x.toFixed(1);
    primary.dataset.orbY = c0.y.toFixed(1);
    primary.dataset.orbPhase = state.phase;
    primary.dataset.orbCopies = String(copies.length);

    for (let i = 0; i < 3; i++) {
      const mirror = orbMirrorRefs.current[i];
      if (!mirror) continue;
      const mc = copies[i + 1];
      if (mc) {
        mirror.style.opacity = '1';
        mirror.style.pointerEvents = 'auto';
        mirror.style.transform = `translate3d(${mc.x.toFixed(2)}px, ${mc.y.toFixed(2)}px, 0)${stretchTransform}`;
      } else {
        mirror.style.opacity = '0';
        mirror.style.pointerEvents = 'none';
      }
    }
  };

  const stopDropletRaf = () => {
    if (dropletRafRef.current !== null) {
      cancelAnimationFrame(dropletRafRef.current);
      dropletRafRef.current = null;
    }
  };

  const startDropletMotion = (initialState: DropletState) => {
    stopDropletRaf();
    dropletRef.current = initialState;
    applyDropletDom(initialState);

    if (initialState.phase === 'idle' || initialState.phase === 'drag') return;

    let lastTs = performance.now();
    const tick = (now: number) => {
      const arena = orbArenaRef.current;
      if (!arena) {
        dropletRafRef.current = null;
        return;
      }
      const dt = Math.min(0.05, Math.max(0.001, (now - lastTs) / 1000));
      lastTs = now;

      const next = stepWaterDropletPhysics(
        dropletRef.current,
        dt,
        arena.clientWidth,
        arena.clientHeight,
        orbSize,
        orbRestInsets
      );
      dropletRef.current = next;
      applyDropletDom(next);

      if (next.phase === 'idle') {
        dropletRafRef.current = null;
        setOrbPos({ x: next.x, y: next.y });
        return;
      }
      dropletRafRef.current = requestAnimationFrame(tick);
    };

    dropletRafRef.current = requestAnimationFrame(tick);
  };

  useLayoutEffect(() => {
    const syncInitialPos = () => {
      const arena = orbArenaRef.current;
      if (!arena) return;
      const w = arena.clientWidth;
      const h = arena.clientHeight;
      setOrbPos((prev) => {
        const clamped = !prev
          ? clampOrbPosition(w - orbSize - 10, h - orbSize - 8, w, h, orbSize, orbRestInsets)
          : clampOrbPosition(prev.x, prev.y, w, h, orbSize, orbRestInsets);
        dropletRef.current = {
          x: clamped.x,
          y: clamped.y,
          vx: 0,
          vy: 0,
          dirX: 1,
          dirY: 0,
          phase: 'idle',
        };
        applyDropletDom(dropletRef.current);
        return clamped;
      });
    };
    const resetStuckDrag = () => {
      if (!dragRef.current?.active) return;
      dragRef.current = null;
      syncInitialPos();
    };
    syncInitialPos();
    window.addEventListener('resize', syncInitialPos);
    window.addEventListener('blur', resetStuckDrag);
    return () => {
      window.removeEventListener('resize', syncInitialPos);
      window.removeEventListener('blur', resetStuckDrag);
      if (settingsSubTimerRef.current !== null) {
        window.clearTimeout(settingsSubTimerRef.current);
      }
      stopFullPlayerAnim();
      stopDropletRaf();
    };
  }, []);

  // Re-sync imperative GPU transform only when orb visibility or track switches
  useLayoutEffect(() => {
    if (!isScreenLocked && !isFullPlayerOpen && currentTrack) {
      applyDropletDom(dropletRef.current);
    }
  }, [isScreenLocked, isFullPlayerOpen, currentTrack?.id]);

  useEffect(() => {
    if (isScreenLocked || isFullPlayerOpen) {
      stopDropletRaf();
      const frame = phoneFrameRef.current;
      if (frame && dropletRef.current.phase !== 'idle') {
        const safe = clampOrbPosition(
          dropletRef.current.x,
          dropletRef.current.y,
          frame.clientWidth,
          frame.clientHeight,
          orbSize,
          orbRestInsets
        );
        dropletRef.current = {
          x: safe.x,
          y: safe.y,
          vx: 0,
          vy: 0,
          dirX: dropletRef.current.dirX,
          dirY: dropletRef.current.dirY,
          phase: 'idle',
        };
        setOrbPos(safe);
      }
    }
  }, [isScreenLocked, isFullPlayerOpen]);

  const handleOpenSettingsTab = () => {
    setActiveTab('settings');
  };

  const [activeEqBandIdx, setActiveEqBandIdx] = useState<number | null>(null);

  const eqPresets: { id: EqualizerPreset; ar: string; en: string }[] = [
    { id: 'normal', ar: 'عادي', en: 'Normal' },
    { id: 'room', ar: 'غرفة', en: 'Room' },
    { id: 'hall', ar: 'قاعة', en: 'Hall' },
    { id: 'stadium', ar: 'ملعب', en: 'Stadium' },
    { id: 'plate', ar: 'صفيحة', en: 'Plate' },
    { id: 'studio', ar: 'استوديو', en: 'Studio' },
  ];

  const eqProfiles: { id: EqProfileId; ar: string; en: string }[] = [
    { id: 'normal', ar: 'عادي', en: 'Normal' },
    { id: 'pop', ar: 'البوب', en: 'Pop' },
    { id: 'classic', ar: 'كلاسيك', en: 'Classic' },
    { id: 'jazz', ar: 'الجاز', en: 'Jazz' },
    { id: 'rock', ar: 'الروك', en: 'Rock' },
    { id: 'custom', ar: 'مخصص', en: 'Custom' },
  ];

  const qualities: AudioQuality[] = ['432Hz', '440Hz'];

  const th = isDark
    ? {
        frame: 'border-[#171126] bg-[#07050b]',
        statusBar: 'bg-[#07050b] text-zinc-300 border-purple-500/10',
        statusChip: 'bg-[#130d24] text-purple-300 hover:text-white',
        statusLock: 'bg-[#130d24] text-zinc-300 hover:text-purple-400',
        notifOverlay: 'bg-[#090611]/95 border-purple-500/30',
        notifCard: 'bg-[#130d24] border-purple-500/30',
        lockBg: 'bg-[#050308]',
        lockCard: 'bg-[#130d24]/95 border-purple-500/30',
        lockBtn: 'bg-[#130d24] border-purple-500/30 text-white hover:bg-purple-600/20',
        card: 'bg-[#0c0817] border-purple-500/20',
        cardRow: 'bg-transparent border-transparent hover:bg-purple-500/5',
        cardRowActive: 'bg-[#130d24] border-purple-500',
        playlistCard: 'bg-transparent border-transparent hover:bg-purple-500/5',
        playlistOpenBtn: 'bg-black/70 border-purple-500/25 text-purple-300 hover:bg-purple-600/25 hover:text-white',
        surface: 'bg-[#130d24]',
        iconWell: 'bg-black border-purple-500/25',
        iconWellAlt: 'bg-purple-500/15 border-purple-500/25 text-purple-400',
        textPrimary: 'text-white',
        textSecondary: 'text-zinc-300',
        textMuted: 'text-zinc-400',
        accent: 'text-purple-400',
        divide: 'divide-white/5',
        hoverRow: 'hover:bg-white/5',
        chipIdle: 'bg-[#130d24] border-white/10 text-zinc-300 hover:border-purple-500/40',
        chipBtnIdle: 'bg-[#130d24] border-white/10 text-zinc-300',
        pillIdle: 'bg-[#130d24] text-zinc-400',
        input: 'bg-[#07050b] border-purple-500/30 text-white placeholder-zinc-500',
        badgeBg: 'bg-[#130d24] text-zinc-400',
        vipCard: 'bg-gradient-to-br from-[#1e0e38] via-[#0c0817] to-black border-purple-500/35',
        vipPillIdle: 'bg-[#130d24] border-purple-500/30 text-zinc-200',
        navBar: 'bg-[#0c0817]/95 border-purple-500/25',
        navActive: 'bg-purple-500/20 border border-purple-500/40 text-white',
        navIdle: 'text-zinc-400 hover:text-zinc-200',
        orbRingBg: '#0c0817',
        fullPlayerBg: 'bg-[#07050b]',
        fullPlayerCircle: 'bg-[#0c0817]',
        fullPlayerIconHover: 'hover:bg-white/10',
        inactiveTrack: 'rgba(255,255,255,0.12)',
        barBg: 'bg-white/10',
      }
    : {
        frame: 'border-[#d8d0ea] bg-[#ffffff]',
        statusBar: 'bg-white text-zinc-800 border-purple-500/15',
        statusChip: 'bg-[#f1ecf9] text-purple-700 hover:text-purple-900',
        statusLock: 'bg-[#f1ecf9] text-zinc-700 hover:text-purple-700',
        notifOverlay: 'bg-white/95 border-purple-300/60',
        notifCard: 'bg-[#f5f1fc] border-purple-300/50',
        lockBg: 'bg-[#f5f2fc]',
        lockCard: 'bg-white/95 border-purple-300/60',
        lockBtn: 'bg-white border-purple-300 text-[#110b1f] hover:bg-purple-50',
        card: 'bg-[#f6f3fc] border-purple-300/60',
        cardRow: 'bg-transparent border-transparent hover:bg-purple-600/5',
        cardRowActive: 'bg-[#ede7fa] border-purple-600',
        playlistCard: 'bg-transparent border-transparent hover:bg-purple-600/5',
        playlistOpenBtn: 'bg-white border-purple-300 text-purple-700 hover:bg-purple-600 hover:text-white',
        surface: 'bg-[#ede7fa]',
        iconWell: 'bg-white border-purple-300/60',
        iconWellAlt: 'bg-purple-600/10 border-purple-500/25 text-purple-700',
        textPrimary: 'text-[#110b1f]',
        textSecondary: 'text-zinc-700',
        textMuted: 'text-zinc-600',
        accent: 'text-purple-700',
        divide: 'divide-purple-950/10',
        hoverRow: 'hover:bg-purple-600/5',
        chipIdle: 'bg-white border-purple-200 text-zinc-700 hover:border-purple-400',
        chipBtnIdle: 'bg-white border-purple-200 text-zinc-700',
        pillIdle: 'bg-white border border-purple-200 text-zinc-600',
        input: 'bg-white border-purple-300 text-[#110b1f] placeholder-zinc-400',
        badgeBg: 'bg-white border border-purple-200 text-zinc-700',
        vipCard: 'bg-gradient-to-br from-[#efe8fc] via-white to-[#f6f2fd] border-purple-300',
        vipPillIdle: 'bg-white border-purple-300 text-purple-900',
        navBar: 'bg-white/95 border-purple-300/60',
        navActive: 'bg-purple-600/12 border border-purple-500/35 text-purple-800',
        navIdle: 'text-zinc-500 hover:text-zinc-900',
        orbRingBg: '#ffffff',
        fullPlayerBg: 'bg-[#ffffff]',
        fullPlayerCircle: 'bg-[#f6f3fc]',
        fullPlayerIconHover: 'hover:bg-purple-600/10',
        inactiveTrack: 'rgba(17,11,31,0.14)',
        barBg: 'bg-purple-950/10',
      };

  const appearanceBadge =
    themePreference === 'system'
      ? isArabic
        ? 'النظام'
        : 'System'
      : themePreference === 'light'
        ? isArabic
          ? 'فاتح'
          : 'Light'
        : isArabic
          ? 'داكن'
          : 'Dark';

  const settingsBg = isDark ? 'bg-[#07050b]' : 'bg-white';
  const parentSettingsSubPage = resolveParentSettingsSubPage(settingsSubPage);

  const renderSettingsMainView = () => (
    <div data-testid="settings-main-page">
      <h2 className={`text-xl font-extrabold mb-4 ${th.textPrimary}`}>
        {isArabic ? 'الإعدادات' : 'Settings'}
      </h2>

      <div className={`rounded-3xl border overflow-hidden divide-y ${th.card} ${th.divide}`}>
        <button
          type="button"
          onClick={() => setSettingsSubPage('audio')}
          className={`w-full flex items-center gap-3 p-3.5 transition-colors text-start ${th.hoverRow}`}
        >
          <div className={`w-9 h-9 shrink-0 rounded-xl border flex items-center justify-center ${th.iconWellAlt}`}>
            <Volume2 className="w-4 h-4" />
          </div>
          <span className={`flex-1 text-xs font-bold ${th.textPrimary}`}>
            {isArabic ? 'إعدادات التشغيل والصوت' : 'Playback & Audio'}
          </span>
          <span className={`text-[10px] font-mono px-2 py-0.5 rounded ${th.badgeBg}`}>
            {formatAudioFrequency(audioQuality)}
          </span>
          <ChevronRight className={`w-4 h-4 ${th.textMuted} ${isArabic ? 'rotate-180' : ''}`} />
        </button>

        <button
          type="button"
          onClick={() => setSettingsSubPage('storage')}
          className={`w-full flex items-center gap-3 p-3.5 transition-colors text-start ${th.hoverRow}`}
        >
          <div className={`w-9 h-9 shrink-0 rounded-xl border flex items-center justify-center ${th.iconWellAlt}`}>
            <Trash2 className="w-4 h-4" />
          </div>
          <span className={`flex-1 text-xs font-bold ${th.textPrimary}`}>
            {isArabic ? 'التخزين والبيانات' : 'Storage & Data'}
          </span>
          <span className={`text-[10px] font-mono px-2 py-0.5 rounded ${th.badgeBg}`}>
            248.5 MB
          </span>
          <ChevronRight className={`w-4 h-4 ${th.textMuted} ${isArabic ? 'rotate-180' : ''}`} />
        </button>

        <button
          type="button"
          onClick={() => setSettingsSubPage('appearance')}
          className={`w-full flex items-center gap-3 p-3.5 transition-colors text-start ${th.hoverRow}`}
        >
          <div className={`w-9 h-9 shrink-0 rounded-xl border flex items-center justify-center ${th.iconWellAlt}`}>
            <Moon className="w-4 h-4" />
          </div>
          <span className={`flex-1 text-xs font-bold ${th.textPrimary}`}>
            {isArabic ? 'المظهر والعرض' : 'Appearance & Display'}
          </span>
          <span className={`text-[10px] px-2 py-0.5 rounded ${th.badgeBg}`}>
            {appearanceBadge}
          </span>
          <ChevronRight className={`w-4 h-4 ${th.textMuted} ${isArabic ? 'rotate-180' : ''}`} />
        </button>

        <button
          type="button"
          onClick={() => setSettingsSubPage('notifications')}
          className={`w-full flex items-center gap-3 p-3.5 transition-colors text-start ${th.hoverRow}`}
        >
          <div className={`w-9 h-9 shrink-0 rounded-xl border flex items-center justify-center ${th.iconWellAlt}`}>
            <Bell className="w-4 h-4" />
          </div>
          <span className={`flex-1 text-xs font-bold ${th.textPrimary}`}>
            {isArabic ? 'الإشعارات والخصوصية' : 'Notifications & Privacy'}
          </span>
          <ChevronRight className={`w-4 h-4 ${th.textMuted} ${isArabic ? 'rotate-180' : ''}`} />
        </button>

        <button
          type="button"
          onClick={() => setSettingsSubPage('about')}
          className={`w-full flex items-center gap-3 p-3.5 transition-colors text-start ${th.hoverRow}`}
        >
          <div className={`w-9 h-9 shrink-0 rounded-xl border flex items-center justify-center ${th.iconWellAlt}`}>
            <Info className="w-4 h-4" />
          </div>
          <span className={`flex-1 text-xs font-bold ${th.textPrimary}`}>
            {isArabic ? 'الدعم وحول التطبيق' : 'About & Support'}
          </span>
          <span className={`text-[10px] font-mono px-2 py-0.5 rounded ${th.badgeBg}`}>
            1.0.0
          </span>
          <ChevronRight className={`w-4 h-4 ${th.textMuted} ${isArabic ? 'rotate-180' : ''}`} />
        </button>
      </div>
    </div>
  );

  const renderSettingsAboutView = () => (
    <div data-testid="settings-about-page">
      <button
        type="button"
        onClick={() => setSettingsSubPage('main')}
        className={`flex items-center gap-1.5 text-xs font-bold mb-3 ${th.accent}`}
      >
        <ArrowLeft className={`w-3.5 h-3.5 ${isArabic ? 'rotate-180' : ''}`} />
        <span>{isArabic ? 'رجوع' : 'Back'}</span>
      </button>
      <div className={`rounded-3xl border divide-y overflow-hidden ${th.card} ${th.divide}`}>
        <button
          type="button"
          onClick={() => triggerSplashSequence(1550)}
          className={`w-full p-4 flex items-center gap-3.5 text-start transition-colors ${th.hoverRow}`}
          data-testid="replay-splash-btn"
        >
          <img
            src={viorikLogoUrl}
            alt="Viorik App Icon"
            referrerPolicy="no-referrer"
            className="w-12 h-12 rounded-2xl border border-purple-500/40 object-cover shrink-0 shadow-md shadow-purple-900/30"
          />
          <div className="flex-1 min-w-0">
            <p className={`text-xs font-bold ${th.textPrimary}`}>
              {isArabic ? 'أيقونة التطبيق وشاشة البداية' : 'App Icon & Splash Screen'}
            </p>
            <p className={`text-[11px] mt-0.5 ${th.textMuted}`}>
              {isArabic ? 'اضغط لمعاينة شاشة الدخول' : 'Tap to preview launch screen'}
            </p>
          </div>
          <ChevronRight className={`w-4 h-4 ${th.textMuted} ${isArabic ? 'rotate-180' : ''}`} />
        </button>
        <div className="p-4 flex items-center justify-between">
          <span className={`text-xs font-bold ${th.textPrimary}`}>
            {isArabic ? 'رقم الإصدار' : 'App Version'}
          </span>
          <span className={`text-xs font-mono ${th.accent}`}>1.0.0</span>
        </div>
        <a
          href="/privacy-policy.html"
          target="_blank"
          rel="noopener noreferrer"
          draggable={false}
          className={`w-full p-4 flex items-center justify-between text-xs font-bold ${th.textPrimary} ${th.hoverRow}`}
        >
          <span className="flex items-center gap-2">
            <Shield className={`w-4 h-4 ${th.accent}`} />
            {isArabic ? 'سياسة الخصوصية' : 'Privacy Policy'}
          </span>
          <ExternalLink className={`w-4 h-4 ${th.textMuted}`} />
        </a>
        <a
          href="/terms-of-service.html"
          target="_blank"
          rel="noopener noreferrer"
          draggable={false}
          className={`w-full p-4 flex items-center justify-between text-xs font-bold ${th.textPrimary} ${th.hoverRow}`}
        >
          <span className="flex items-center gap-2">
            <FileText className={`w-4 h-4 ${th.accent}`} />
            {isArabic ? 'شروط الاستخدام' : 'Terms of Service'}
          </span>
          <ExternalLink className={`w-4 h-4 ${th.textMuted}`} />
        </a>
        <button
          type="button"
          onClick={() => setSettingsSubPage('support')}
          className={`w-full p-4 flex items-center justify-between text-xs font-bold ${th.textPrimary} ${th.hoverRow}`}
        >
          <span>{isArabic ? 'اتصل بنا / الدعم' : 'Contact Support'}</span>
          <ChevronRight className={`w-4 h-4 ${th.textMuted} ${isArabic ? 'rotate-180' : ''}`} />
        </button>
      </div>
    </div>
  );

  return (
    <div
      ref={phoneFrameRef}
      className={`relative mx-auto w-full max-w-[392px] h-[calc(100dvh-136px)] min-h-[580px] lg:h-[770px] rounded-[36px] lg:rounded-[44px] border-[6px] lg:border-[8px] ${th.frame} shadow-2xl overflow-hidden flex flex-col select-none transition-colors`}
      data-testid="phone-preview-frame"
      data-theme={isDark ? 'dark' : 'light'}
      data-lang={isArabic ? 'ar' : 'en'}
    >
      {/* Android Status Bar (Click to pull notification shade / Lock toggle) */}
      <div className={`shrink-0 h-9 px-5 flex items-center justify-between text-[11px] font-mono border-b z-30 transition-colors ${th.statusBar}`}>
        <div className="flex items-center gap-2">
          <span>9:41</span>
          <button
            type="button"
            onClick={() => triggerSplashSequence(1550)}
            className="w-4 h-4 rounded overflow-hidden border border-purple-500/40 shrink-0 hover:scale-110 transition-transform"
            aria-label={isArabic ? 'عرض شاشة البداية' : 'Replay splash screen'}
            title={isArabic ? 'معاينة شاشة البداية' : 'Replay splash screen'}
          >
            <img
              src={viorikLogoUrl}
              alt="Viorik icon"
              referrerPolicy="no-referrer"
              className="w-full h-full object-cover"
            />
          </button>
          {currentTrack && (
            <button
              type="button"
              onClick={() => setIsNotificationShadeOpen((v) => !v)}
              data-testid="status-bar-droplet-notif"
              className={`relative flex items-center justify-center rounded-full p-0.5 transition-all ${
                isPlaying
                  ? 'text-purple-400 drop-shadow-[0_0_6px_rgba(168,85,247,0.85)]'
                  : 'opacity-70 hover:opacity-100'
              }`}
              aria-label={
                isArabic ? 'أيقونة إشعار تشغيل الصوت' : 'Active playback notification icon'
              }
              title={currentTrack.title}
            >
              <DropletNotifIcon className={`w-3.5 h-3.5 ${isPlaying ? 'animate-pulse' : ''}`} />
            </button>
          )}
        </div>
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => setIsNotificationShadeOpen((v) => !v)}
            className={`px-2 py-0.5 rounded transition-colors text-[10px] font-sans ${th.statusChip}`}
            aria-label={isArabic ? 'فتح شريط الإشعارات' : 'Toggle notification shade'}
          >
            {isNotificationShadeOpen
              ? isArabic
                ? 'إخفاء الإشعار'
                : 'Hide Bar'
              : isArabic
                ? 'الإشعارات'
                : 'Notif Bar'}
          </button>
          <button
            type="button"
            onClick={onToggleScreenLock}
            className={`p-1 rounded transition-colors ${th.statusLock}`}
            aria-label={isArabic ? 'قفل الشاشة' : 'Lock screen'}
            title={isArabic ? 'تجربة قفل الشاشة' : 'Test lockscreen playback'}
          >
            <Lock className="w-3 h-3" />
          </button>
        </div>
      </div>

      {/* Pull-down Android Notification Bar Preview */}
      {isNotificationShadeOpen && !isScreenLocked && (
        <div className={`absolute top-9 inset-x-0 z-40 p-3 backdrop-blur-md border-b shadow-xl ${th.notifOverlay}`}>
          <div className={`rounded-2xl border p-3 ${th.notifCard}`}>
            <div className={`flex items-center justify-between text-[10px] mb-2 ${th.accent}`}>
              <div className="flex items-center gap-1.5">
                <DropletNotifIcon className="w-3.5 h-3.5 shrink-0" />
                <span className="font-semibold">Viorik · Media3</span>
              </div>
              <button
                type="button"
                onClick={() => setIsNotificationShadeOpen(false)}
                className={`${th.textMuted} hover:opacity-80 px-1`}
                aria-label="Close notification"
              >
                <X className="w-3.5 h-3.5" />
              </button>
            </div>
            <div className="flex items-center justify-between gap-2.5">
              <div className="w-10 h-10 rounded-xl overflow-hidden border border-purple-500/35 shrink-0 bg-[#07050B] shadow-sm shadow-purple-500/20">
                <img
                  src={viorikLogoUrl}
                  alt="Viorik notification artwork"
                  referrerPolicy="no-referrer"
                  className="w-full h-full object-cover"
                />
              </div>
              <div className="min-w-0 flex-1">
                <p className={`text-xs font-bold truncate ${th.textPrimary}`}>
                  {currentTrack?.title ?? 'Viorik'}
                </p>
                <p className={`text-[10px] font-mono ${th.textMuted}`}>
                  {formatDuration(clampedTime)} / {formatDuration(safeDuration)}
                </p>
              </div>
              <div className="flex items-center gap-1">
                <button
                  type="button"
                  onClick={onPrevious}
                  className={`w-8 h-8 rounded-full flex items-center justify-center hover:bg-purple-500/20 ${th.textSecondary}`}
                  aria-label="Notification Previous"
                >
                  <SkipBack className="w-4 h-4" />
                </button>
                <button
                  type="button"
                  onClick={onPlayPause}
                  className="w-9 h-9 rounded-full bg-purple-600 flex items-center justify-center text-white"
                  aria-label={isPlaying ? 'Notification Pause' : 'Notification Play'}
                >
                  {isPlaying ? <Pause className="w-4 h-4" /> : <Play className="w-4 h-4" />}
                </button>
                <button
                  type="button"
                  onClick={onNext}
                  className={`w-8 h-8 rounded-full flex items-center justify-center hover:bg-purple-500/20 ${th.textSecondary}`}
                  aria-label="Notification Next"
                >
                  <SkipForward className="w-4 h-4" />
                </button>
                <button
                  type="button"
                  onClick={onStop}
                  className={`w-8 h-8 rounded-full flex items-center justify-center hover:bg-purple-500/20 ${th.textSecondary}`}
                  aria-label="Notification Stop"
                >
                  <Square className="w-3.5 h-3.5 fill-current" />
                </button>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Lockscreen Mode Preview (Audio continues when screen locked) */}
      {isScreenLocked ? (
        <div
          className={`flex-1 flex flex-col justify-between p-6 text-center ${th.lockBg}`}
          data-testid="phone-lockscreen"
        >
          <div className="pt-8">
            <p className={`text-5xl font-mono font-bold tracking-tight ${th.textPrimary}`}>09:41</p>
            <p className={`text-xs mt-2 ${th.textMuted}`}>
              {isArabic ? 'الشاشة مقفلة · الصوت مستمر في الخلفية' : 'Screen locked · Background audio active'}
            </p>
          </div>

          {currentTrack && (
            <div className={`rounded-3xl border p-4 text-left ${th.lockCard}`}>
              <div className={`flex items-center justify-between text-[10px] mb-2 ${th.accent}`}>
                <span className="flex items-center gap-1.5 font-semibold">
                  <DropletNotifIcon className="w-3.5 h-3.5 shrink-0" />
                  <span>Viorik</span>
                </span>
                <span className="font-mono">{formatMultiplier(speedRate)}</span>
              </div>
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-xl overflow-hidden border border-purple-500/35 shrink-0 bg-[#07050B]">
                  <img
                    src={viorikLogoUrl}
                    alt="Viorik artwork"
                    referrerPolicy="no-referrer"
                    className="w-full h-full object-cover"
                  />
                </div>
                <p className={`text-sm font-bold truncate ${th.textPrimary}`}>{currentTrack.title}</p>
              </div>
              <div className="mt-3 flex items-center justify-between gap-3">
                <span className={`text-[10px] font-mono ${th.textMuted}`}>
                  {formatDuration(clampedTime)}
                </span>
                <div className={`flex-1 h-1 rounded-full overflow-hidden ${th.barBg}`}>
                  <div
                    className="h-full bg-purple-500"
                    style={{ width: `${Math.min(100, (clampedTime / safeDuration) * 100)}%` }}
                  />
                </div>
                <span className={`text-[10px] font-mono ${th.textMuted}`}>
                  {formatDuration(safeDuration)}
                </span>
              </div>
              <div className="mt-3 flex items-center justify-center gap-5">
                <button
                  type="button"
                  onClick={onPrevious}
                  className={`w-10 h-10 rounded-full flex items-center justify-center hover:bg-purple-500/20 ${th.textPrimary}`}
                  aria-label="Lockscreen Previous"
                >
                  <SkipBack className="w-5 h-5" />
                </button>
                <button
                  type="button"
                  onClick={onPlayPause}
                  className="w-12 h-12 rounded-full bg-purple-600 flex items-center justify-center text-white"
                  aria-label={isPlaying ? 'Lockscreen Pause' : 'Lockscreen Play'}
                >
                  {isPlaying ? <Pause className="w-5 h-5" /> : <Play className="w-5 h-5" />}
                </button>
                <button
                  type="button"
                  onClick={onNext}
                  className={`w-10 h-10 rounded-full flex items-center justify-center hover:bg-purple-500/20 ${th.textPrimary}`}
                  aria-label="Lockscreen Next"
                >
                  <SkipForward className="w-5 h-5" />
                </button>
              </div>
            </div>
          )}

          <button
            type="button"
            onClick={onToggleScreenLock}
            className={`mx-auto px-5 py-2.5 rounded-xl border text-xs font-semibold transition-colors ${th.lockBtn}`}
          >
            {isArabic ? 'فتح الشاشة' : 'Unlock Screen'}
          </button>
        </div>
      ) : (
        /* Main Active Flutter App Screens — 1:1 Finger-Following Horizontal Carousel */
        <div
          ref={pagerViewportRef}
          className="relative flex-1 overflow-hidden touch-pan-y overscroll-x-none select-none"
          dir="ltr"
          onDragStart={(e) => e.preventDefault()}
          onPointerDown={(e) => {
            const target = e.target as HTMLElement;
            if (
              target.closest('input, textarea, select, [data-testid="floating-mini-orb"], [data-orb-mirror="true"]')
            ) {
              return;
            }
            if (settingsSubTimerRef.current !== null) {
              window.clearTimeout(settingsSubTimerRef.current);
              settingsSubTimerRef.current = null;
              if (settingsSubSettling === 'pop-right' || settingsSubSettling === 'pop-left') {
                setSettingsSubPage(resolveParentSettingsSubPage(settingsSubPage));
              }
              setSettingsSubSettling('none');
              setSettingsSubSwipeX(0);
            }
            const now = performance.now();
            suppressClickAfterSwipeRef.current = false;
            tabSwipeRef.current = {
              active: true,
              pointerId: e.pointerId,
              startX: e.clientX,
              startY: e.clientY,
              lastX: e.clientX,
              lastTime: now,
              vx: 0,
              lockedAxis: 'none',
            };
          }}
          onPointerMove={(e) => {
            const swipe = tabSwipeRef.current;
            if (!swipe || !swipe.active || swipe.pointerId !== e.pointerId) return;
            const dx = e.clientX - swipe.startX;
            const dy = e.clientY - swipe.startY;
            const now = performance.now();
            const dt = Math.max(4, now - swipe.lastTime);
            const instVx = ((e.clientX - swipe.lastX) / dt) * 1000;
            swipe.vx = swipe.vx * 0.45 + instVx * 0.55;
            swipe.lastX = e.clientX;
            swipe.lastTime = now;

            if (swipe.lockedAxis === 'none') {
              // High-sensitivity 3px horizontal lock so finger immediately grabs the page
              if (Math.abs(dx) >= 3 && Math.abs(dx) >= Math.abs(dy) * 0.75) {
                swipe.lockedAxis = 'x';
                suppressClickAfterSwipeRef.current = true;
                if (eqBandDragRef.current?.pointerId === e.pointerId) {
                  eqBandDragRef.current.aborted = true;
                  eqBandDragRef.current = null;
                  setActiveEqBandIdx(null);
                }
                if (activeTab === 'settings' && settingsSubPage !== 'main') {
                  setSettingsSubSettling('none');
                  setIsSettingsSubSwiping(true);
                } else {
                  setIsTabSwiping(true);
                }
                try {
                  e.currentTarget.setPointerCapture(e.pointerId);
                } catch {
                  // Ignore if pointer capture unavailable
                }
              } else if (Math.abs(dy) >= 6 && Math.abs(dy) > Math.abs(dx) * 1.1) {
                swipe.lockedAxis = 'y';
                return;
              } else {
                return;
              }
            }
            if (swipe.lockedAxis === 'x') {
              const width = pagerViewportRef.current?.clientWidth || 360;
              if (activeTab === 'settings' && settingsSubPage !== 'main') {
                setTabSwipeOffsetX(0);
                const clampedDx = clampSubPageDragOffset(dx, width, isArabic);
                if (clampedDx !== 0) {
                  settingsSubDragDirRef.current = clampedDx < 0 ? -1 : 1;
                }
                setSettingsSubSwipeX(clampedDx);
              } else {
                setSettingsSubSwipeX(0);
                setTabSwipeOffsetX(
                  clampPagerDragOffset(dx, activeTabIndex, TAB_ORDER.length, width)
                );
              }
            }
          }}
          onPointerUp={(e) => {
            const swipe = tabSwipeRef.current;
            tabSwipeRef.current = null;
            if (!swipe || swipe.pointerId !== e.pointerId) return;
            if (e.currentTarget.hasPointerCapture(e.pointerId)) {
              try {
                e.currentTarget.releasePointerCapture(e.pointerId);
              } catch {
                // Ignore
              }
            }
            const dx = e.clientX - swipe.startX;
            const wasHorizontal = swipe.lockedAxis === 'x';
            setIsTabSwiping(false);
            setTabSwipeOffsetX(0);
            if (wasHorizontal) {
              const width = pagerViewportRef.current?.clientWidth || 360;
              if (activeTab === 'settings' && settingsSubPage !== 'main') {
                setIsSettingsSubSwiping(false);
                if (resolveSubPageSwipeBack(dx, swipe.vx, width, isArabic)) {
                  const dir = dx < 0 ? -1 : 1;
                  setSettingsSubSettling(dir > 0 ? 'pop-right' : 'pop-left');
                  setSettingsSubSwipeX(dir * width);
                  settingsSubTimerRef.current = window.setTimeout(() => {
                    settingsSubTimerRef.current = null;
                    setSettingsSubPage(resolveParentSettingsSubPage(settingsSubPage));
                    setSettingsSubSettling('none');
                    setSettingsSubSwipeX(0);
                  }, 205);
                } else {
                  const isLeft = dx < 0 || settingsSubDragDirRef.current < 0;
                  setSettingsSubSettling(isLeft ? 'cancel-left' : 'cancel-right');
                  setSettingsSubSwipeX(0);
                  settingsSubTimerRef.current = window.setTimeout(() => {
                    settingsSubTimerRef.current = null;
                    setSettingsSubSettling('none');
                  }, 205);
                }
              } else {
                setIsSettingsSubSwiping(false);
                setSettingsSubSwipeX(0);
                const outcome = resolvePagerSwipeTarget(
                  activeTabIndex,
                  TAB_ORDER.length,
                  dx,
                  swipe.vx,
                  width
                );
                if (outcome.switched) {
                  setActiveTab(TAB_ORDER[outcome.targetIndex]);
                }
              }
              window.setTimeout(() => {
                suppressClickAfterSwipeRef.current = false;
              }, 60);
            } else {
              setIsSettingsSubSwiping(false);
              setSettingsSubSwipeX(0);
            }
          }}
          onPointerCancel={(e) => {
            const swipe = tabSwipeRef.current;
            tabSwipeRef.current = null;
            if (swipe && e.currentTarget.hasPointerCapture(e.pointerId)) {
              try {
                e.currentTarget.releasePointerCapture(e.pointerId);
              } catch {
                // Ignore
              }
            }
            setIsTabSwiping(false);
            setTabSwipeOffsetX(0);
            setIsSettingsSubSwiping(false);
            setSettingsSubSettling(
              settingsSubSwipeX !== 0
                ? settingsSubSwipeX < 0 || settingsSubDragDirRef.current < 0
                  ? 'cancel-left'
                  : 'cancel-right'
                : 'none'
            );
            setSettingsSubSwipeX(0);
            if (settingsSubTimerRef.current !== null) {
              window.clearTimeout(settingsSubTimerRef.current);
            }
            settingsSubTimerRef.current = window.setTimeout(() => {
              settingsSubTimerRef.current = null;
              setSettingsSubSettling('none');
            }, 205);
            window.setTimeout(() => {
              suppressClickAfterSwipeRef.current = false;
            }, 60);
          }}
          onClickCapture={(e) => {
            if (suppressClickAfterSwipeRef.current) {
              e.stopPropagation();
              e.preventDefault();
            }
          }}
          onClick={(e) => {
            if (
              activeTab === 'home' &&
              isSearchOpen &&
              searchQuery.trim().length === 0 &&
              searchContainerRef.current &&
              !searchContainerRef.current.contains(e.target as Node)
            ) {
              setIsSearchOpen(false);
            }
          }}
        >
          <div
            className="flex h-full w-full will-change-transform"
            style={{
              transform: `translate3d(calc(${-activeTabIndex * 100}% + ${tabSwipeOffsetX}px), 0, 0)`,
              transition: isTabSwiping ? 'none' : 'transform 220ms cubic-bezier(0.22, 1, 0.36, 1)',
            }}
          >
          {/* TAB 1: HOME SCREEN (Physical Slot 2: order-2, right of Subscriptions, left of Playlists) */}
          <div
            data-testid="screen-home"
            dir={isArabic ? 'rtl' : 'ltr'}
            aria-hidden={activeTab !== 'home'}
            className={`order-2 w-full h-full shrink-0 overflow-y-auto overflow-x-hidden no-scrollbar px-4 pt-3 pb-40 ${
              activeTab === 'home' ? 'pointer-events-auto' : 'pointer-events-none'
            }`}
          >
              {/* Top header stays fixed in place ("Viorik" never covered); Search bar floats directly beneath it over the music list without shifting layout */}
              <div
                ref={searchContainerRef}
                className="relative mb-3"
              >
                <div className="flex items-center justify-between h-10" dir="ltr">
                  <h2
                    data-testid="home-app-title"
                    className={`text-[22px] font-bold tracking-tight ${th.textPrimary}`}
                  >
                    Viorik
                  </h2>
                  <div className="flex items-center gap-2">
                    {onImportAudioFiles && (
                      <>
                        <input
                          ref={audioUploadInputRef}
                          type="file"
                          accept="audio/*,.mp3,.wav,.m4a,.aac,.ogg,.flac"
                          multiple
                          className="hidden"
                          onChange={(e) => {
                            if (e.target.files && e.target.files.length > 0) {
                              setHasActivatedTrack(true);
                              onImportAudioFiles(e.target.files);
                              e.target.value = '';
                            }
                          }}
                        />
                        <button
                          type="button"
                          data-testid="import-audio-btn"
                          onClick={(e) => {
                            e.stopPropagation();
                            audioUploadInputRef.current?.click();
                          }}
                          className={`w-10 h-10 rounded-xl border flex items-center justify-center transition-colors ${th.surface} border-purple-500/25 ${th.accent} hover:bg-purple-500/20`}
                          aria-label={isArabic ? 'استيراد ملف صوتي للتجربة' : 'Import audio file to test'}
                          title={isArabic ? 'ارفع أغنيتك لتجربة الصوت' : 'Upload your track to test audio'}
                        >
                          <Upload className="w-4 h-4" />
                        </button>
                      </>
                    )}
                    <button
                      type="button"
                      onClick={(e) => {
                        e.stopPropagation();
                        if (isSearchOpen) {
                          if (searchQuery.trim().length === 0) {
                            setIsSearchOpen(false);
                          } else {
                            searchInputRef.current?.focus();
                          }
                        } else {
                          setIsSearchOpen(true);
                          window.requestAnimationFrame(() => searchInputRef.current?.focus());
                        }
                      }}
                      className={`w-10 h-10 rounded-xl border flex items-center justify-center transition-colors ${
                        isSearchOpen
                          ? 'bg-purple-600 border-purple-500 text-white shadow-sm shadow-purple-600/30'
                          : `${th.surface} border-purple-500/25 ${th.accent} hover:bg-purple-500/20`
                      }`}
                      aria-label={isArabic ? 'بحث' : 'Search tracks'}
                      aria-expanded={isSearchOpen}
                    >
                      <Search className="w-4 h-4" />
                    </button>
                  </div>
                </div>

                {isSearchOpen && (
                  <div
                    data-testid="home-top-search-bar"
                    dir={isArabic ? 'rtl' : 'ltr'}
                    onClick={(e) => e.stopPropagation()}
                    className={`absolute left-0 right-0 top-[44px] z-20 h-10 rounded-2xl border flex items-center gap-2 px-3 backdrop-blur-md transition-all ${
                      isDark
                        ? 'bg-[#120c22]/95 border-purple-500/55 text-white shadow-[0_12px_28px_rgba(0,0,0,0.65)]'
                        : 'bg-white/95 border-purple-400/75 text-[#110b1f] shadow-[0_12px_28px_rgba(88,28,135,0.16)]'
                    }`}
                  >
                    <Search className={`w-4 h-4 shrink-0 ${th.accent}`} />
                    <input
                      ref={searchInputRef}
                      type="text"
                      autoFocus
                      value={searchQuery}
                      onChange={(e) => setSearchQuery(e.target.value)}
                      placeholder={isArabic ? 'ابحث عن أغنية...' : 'Search tracks...'}
                      className={`flex-1 min-w-0 bg-transparent text-xs focus:outline-none ${
                        isDark ? 'placeholder-zinc-400' : 'placeholder-zinc-400'
                      }`}
                    />
                    <button
                      type="button"
                      onClick={() => {
                        setSearchQuery('');
                        setIsSearchOpen(false);
                      }}
                      className={`w-6 h-6 rounded-full flex items-center justify-center transition-colors ${th.textMuted} hover:text-purple-400`}
                      aria-label={isArabic ? 'إغلاق البحث' : 'Close search'}
                    >
                      <X className="w-3.5 h-3.5" />
                    </button>
                  </div>
                )}
              </div>

              <div className={`flex items-center gap-1.5 mb-2.5 text-xs font-mono ${th.textMuted}`}>
                <Music className={`w-3.5 h-3.5 ${th.accent}`} />
                <span>({filteredTracks.length})</span>
              </div>

              {filteredTracks.length === 0 ? (
                <div className={`rounded-2xl border p-6 text-center text-xs ${th.card} ${th.textMuted}`}>
                  {isArabic ? 'لا توجد نتائج مطابقة' : 'No matching tracks found'}
                </div>
              ) : (
                <div className="space-y-2">
                  {filteredTracks.map((track) => {
                    const isCurrent = currentTrack?.id === track.id;
                    const isHighlighted = isCurrent && hasActivatedTrack;
                    return (
                      <button
                        key={track.id}
                        type="button"
                        data-active={isHighlighted ? 'true' : 'false'}
                        onClick={(e) => {
                          triggerTrackTapRipple(track.id, e);
                          setHasActivatedTrack(true);
                          const action = getTrackTapAction(
                            isCurrent && activePlaylistId === null,
                            isPlaying
                          );
                          if (action === 'open_full_player') {
                            openFullPlayerAt(e.clientX, e.clientY);
                          } else if (action === 'resume_or_play') {
                            onPlayPause();
                          } else {
                            onSelectTrack(track);
                          }
                          if (isSearchOpen) {
                            setIsSearchOpen(false);
                            setSearchQuery('');
                          }
                        }}
                        className={`relative overflow-hidden w-full flex items-center gap-3 p-2.5 rounded-2xl border text-start transition-colors ${
                          isHighlighted ? th.cardRowActive : th.cardRow
                        }`}
                      >
                        {trackTapRipple?.trackId === track.id && (
                          <span
                            key={trackTapRipple.key}
                            aria-hidden="true"
                            style={{ left: trackTapRipple.x, top: trackTapRipple.y }}
                            className="pointer-events-none absolute w-24 h-24 rounded-full border-2 border-purple-500/70 bg-purple-500/20 viorik-tap-wave"
                          />
                        )}
                        <div className={`w-10 h-10 shrink-0 rounded-xl border flex items-center justify-center ${th.iconWell}`}>
                          <Music
                            className={`w-4 h-4 ${
                              isHighlighted && isPlaying ? th.accent : th.textMuted
                            }`}
                          />
                        </div>
                        <span
                          className={`flex-1 min-w-0 truncate text-xs font-bold ${
                            isHighlighted ? th.accent : th.textPrimary
                          }`}
                        >
                          {track.title}
                        </span>
                        {isHighlighted && isPlaying && (
                          <Music className={`w-4 h-4 shrink-0 ${th.accent}`} />
                        )}
                      </button>
                    );
                  })}
                </div>
              )}
            </div>

          {/* TAB 2: PLAYLISTS SCREEN (Physical Slot 3: order-3, right of Home, left of Settings) */}
          <div
            data-testid="screen-playlists"
            dir={isArabic ? 'rtl' : 'ltr'}
            aria-hidden={activeTab !== 'playlists'}
            className={`order-3 w-full h-full shrink-0 overflow-y-auto overflow-x-hidden no-scrollbar px-4 pt-3 pb-40 ${
              activeTab === 'playlists' ? 'pointer-events-auto' : 'pointer-events-none'
            }`}
          >
          {(() => {
            const selectedPlaylist = selectedPlaylistId
              ? playlists.find((p) => p.id === selectedPlaylistId) ?? null
              : null;

            if (selectedPlaylist) {
              const playlistTracks = getPlaylistTracks(tracks, selectedPlaylist);

              return (
                <div data-testid="screen-playlist-detail">
                  <div className="flex items-center justify-between gap-2 mb-3">
                    <button
                      type="button"
                      onClick={() => {
                        setSelectedPlaylistId(null);
                        setIsAddToPlaylistOpen(false);
                      }}
                      className={`flex items-center gap-1.5 text-xs font-bold py-1 shrink-0 ${th.accent}`}
                    >
                      <ArrowLeft className="w-3.5 h-3.5" />
                      <span>{isArabic ? 'رجوع' : 'Back'}</span>
                    </button>

                    <button
                      type="button"
                      onClick={() => setIsAddToPlaylistOpen((v) => !v)}
                      className={`px-3 py-1.5 rounded-xl text-[11px] font-bold border flex items-center gap-1 transition-colors shrink-0 ${
                        isAddToPlaylistOpen
                          ? 'bg-purple-600 border-purple-500 text-white'
                          : `${th.surface} border-purple-500/30 ${th.accent} hover:bg-purple-500/20`
                      }`}
                    >
                      <Plus className="w-3.5 h-3.5" />
                      <span>{isArabic ? 'إضافة أغاني' : 'Add Tracks'}</span>
                    </button>
                  </div>

                  {/* Optional Quick Add / Remove Tracks Panel */}
                  {isAddToPlaylistOpen && (
                    <div className={`mb-3 rounded-2xl border p-2.5 space-y-1.5 ${th.card}`}>
                      <p className={`text-[11px] font-bold px-1 mb-1 ${th.accent}`}>
                        {isArabic ? 'اختر الأغاني لإضافتها أو إزالتها:' : 'Tap tracks to add or remove:'}
                      </p>
                      {tracks.map((track) => {
                        const included = selectedPlaylist.trackIds.includes(track.id);
                        return (
                          <button
                            key={track.id}
                            type="button"
                            onClick={() => onToggleTrackInPlaylist(selectedPlaylist.id, track.id)}
                            className={`w-full flex items-center justify-between gap-2 px-2.5 py-2 rounded-xl border text-start text-xs transition-colors ${
                              included
                                ? `bg-purple-600/20 border-purple-500/60 ${th.textPrimary}`
                                : th.chipIdle
                            }`}
                          >
                            <span className="truncate font-semibold">{track.title}</span>
                            <span className={`text-[10px] font-bold shrink-0 ${th.accent}`}>
                              {included ? (isArabic ? 'مضافة ✓' : 'Added ✓') : '+'}
                            </span>
                          </button>
                        );
                      })}
                    </div>
                  )}

                  {/* Tracks Inside This Playlist Only (No playlist card header above tracks) */}
                  {playlistTracks.length === 0 ? (
                    <div className={`rounded-2xl border p-6 text-center text-xs ${th.card} ${th.textMuted}`}>
                      {isArabic ? 'لا توجد أغاني في هذه القائمة بعد' : 'No tracks in this playlist yet'}
                    </div>
                  ) : (
                    <div className="space-y-2">
                      {playlistTracks.map((track) => {
                        const isCurrent =
                          currentTrack?.id === track.id &&
                          activePlaylistId === selectedPlaylist.id;
                        const isHighlighted = isCurrent && hasActivatedTrack;
                        return (
                          <button
                            key={track.id}
                            type="button"
                            data-active={isHighlighted ? 'true' : 'false'}
                            onClick={(e) => {
                              triggerTrackTapRipple(track.id, e);
                              setHasActivatedTrack(true);
                              const action = getTrackTapAction(isCurrent, isPlaying);
                              if (action === 'open_full_player') {
                                openFullPlayerAt(e.clientX, e.clientY);
                              } else if (action === 'resume_or_play') {
                                onPlayPause();
                              } else {
                                onSelectTrackFromPlaylist(track, selectedPlaylist.id);
                              }
                            }}
                            className={`relative overflow-hidden w-full flex items-center gap-3 p-2.5 rounded-2xl border text-start transition-colors ${
                              isHighlighted ? th.cardRowActive : th.cardRow
                            }`}
                          >
                            {trackTapRipple?.trackId === track.id && (
                              <span
                                key={trackTapRipple.key}
                                aria-hidden="true"
                                style={{ left: trackTapRipple.x, top: trackTapRipple.y }}
                                className="pointer-events-none absolute w-24 h-24 rounded-full border-2 border-purple-500/70 bg-purple-500/20 viorik-tap-wave"
                              />
                            )}
                            <div className={`w-10 h-10 shrink-0 rounded-xl border flex items-center justify-center ${th.iconWell}`}>
                              <Music
                                className={`w-4 h-4 ${
                                  isHighlighted && isPlaying ? th.accent : th.textMuted
                                }`}
                              />
                            </div>
                            <span
                              className={`flex-1 min-w-0 truncate text-xs font-bold ${
                                isHighlighted ? th.accent : th.textPrimary
                              }`}
                            >
                              {track.title}
                            </span>
                            {isHighlighted && (
                              <span className={`shrink-0 ${th.accent}`}>
                                {isPlaying ? (
                                  <Pause className="w-4 h-4 fill-current" />
                                ) : (
                                  <Play className="w-4 h-4 fill-current" />
                                )}
                              </span>
                            )}
                          </button>
                        );
                      })}
                    </div>
                  )}
                </div>
              );
            }

            return (
              <div>
                <div className="flex items-center justify-between mb-4">
                  <h2 className={`text-lg font-extrabold ${th.textPrimary}`}>
                    {isArabic ? 'قوائم التشغيل' : 'PLAYLISTS'}
                  </h2>
                  <button
                    type="button"
                    onClick={() => setIsNewPlaylistOpen((v) => !v)}
                    className="px-3 py-2 rounded-2xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-bold flex items-center gap-1.5 transition-colors whitespace-nowrap shrink-0"
                  >
                    <Plus className="w-3.5 h-3.5" />
                    <span>{isArabic ? 'قائمة جديدة' : 'New Playlist'}</span>
                  </button>
                </div>

                {isNewPlaylistOpen && (
                  <form
                    onSubmit={(e) => {
                      e.preventDefault();
                      if (!newPlaylistTitle.trim()) return;
                      onCreatePlaylist(newPlaylistTitle.trim());
                      setNewPlaylistTitle('');
                      setIsNewPlaylistOpen(false);
                    }}
                    className={`mb-4 rounded-2xl border p-3 space-y-2.5 ${th.card}`}
                  >
                    <input
                      type="text"
                      value={newPlaylistTitle}
                      onChange={(e) => setNewPlaylistTitle(e.target.value)}
                      placeholder={isArabic ? 'اسم القائمة الجديدة...' : 'Playlist title...'}
                      className={`w-full rounded-xl border px-3 py-2 text-xs focus:outline-none focus:border-purple-500 ${th.input}`}
                    />
                    <div className="flex items-center justify-end gap-2">
                      <button
                        type="button"
                        onClick={() => setIsNewPlaylistOpen(false)}
                        className={`px-3 py-1.5 rounded-xl text-xs ${th.textMuted}`}
                      >
                        {isArabic ? 'إلغاء' : 'Cancel'}
                      </button>
                      <button
                        type="submit"
                        className="px-3 py-1.5 rounded-xl bg-purple-600 text-xs font-bold text-white"
                      >
                        {isArabic ? 'إنشاء' : 'Create'}
                      </button>
                    </div>
                  </form>
                )}

                {playlists.length === 0 ? (
                  <div
                    className={`rounded-2xl border p-6 text-center text-xs ${th.card} ${th.textMuted}`}
                    data-testid="empty-playlists-card"
                  >
                    {isArabic
                      ? 'لا توجد قوائم بعد — اضغط "قائمة جديدة" لإنشاء قائمتك الأولى.'
                      : 'No playlists yet — tap "New Playlist" to create your first one.'}
                  </div>
                ) : (
                  <div className="space-y-2.5">
                    {playlists.map((pl) => {
                      const plTracks = getPlaylistTracks(tracks, pl);
                      const isActivePl =
                        activePlaylistId === pl.id &&
                        currentTrack != null &&
                        plTracks.some((t) => t.id === currentTrack.id);
                      const isPlPlaying = isActivePl && isPlaying;

                      return (
                        <div
                          key={pl.id}
                          data-active={isActivePl ? 'true' : 'false'}
                          onClick={() => setSelectedPlaylistId(pl.id)}
                          role="button"
                          tabIndex={0}
                          onKeyDown={(e) => {
                            if (e.key === 'Enter' || e.key === ' ') {
                              e.preventDefault();
                              setSelectedPlaylistId(pl.id);
                            }
                          }}
                          className={`flex items-center gap-3 p-2.5 rounded-2xl border cursor-pointer transition-colors ${
                            isActivePl ? th.cardRowActive : th.playlistCard
                          }`}
                        >
                          {/* Dedicated Play/Pause circle button */}
                          <button
                            type="button"
                            onClick={(e) => {
                              e.stopPropagation();
                              onTogglePlaylistPlayPause(pl);
                            }}
                            className={`w-11 h-11 shrink-0 rounded-full flex items-center justify-center transition-colors ${
                              isPlPlaying
                                ? 'bg-purple-600 text-white shadow-md'
                                : `${th.surface} border border-purple-500/30 ${th.accent}`
                            }`}
                            aria-label={isPlPlaying ? `Pause ${pl.title}` : `Play ${pl.title}`}
                          >
                            {isPlPlaying ? (
                              <Pause className="w-4 h-4 fill-current" />
                            ) : (
                              <Play className="w-4 h-4 fill-current translate-x-[1px]" />
                            )}
                          </button>

                          {/* Title & count opens playlist detail ONLY without touching playback */}
                          <div className="flex-1 min-w-0 text-start">
                            <p
                              className={`text-xs font-bold truncate ${
                                isActivePl ? th.accent : th.textPrimary
                              }`}
                            >
                              {pl.title}
                            </p>
                            <p className={`text-[10px] font-mono mt-0.5 ${th.textMuted}`}>
                              ({plTracks.length})
                            </p>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                )}
              </div>
            );
          })()}
          </div>

          {/* TAB 3: SUBSCRIPTIONS ($2 VIP) (Physical Slot 1: order-1, far left) */}
          <div
            data-testid="screen-subscriptions"
            dir={isArabic ? 'rtl' : 'ltr'}
            aria-hidden={activeTab !== 'subscriptions'}
            className={`order-1 w-full h-full shrink-0 overflow-y-auto overflow-x-hidden no-scrollbar px-4 pt-3 pb-40 ${
              activeTab === 'subscriptions' ? 'pointer-events-auto' : 'pointer-events-none'
            }`}
          >
              <p className={`text-[11px] font-bold mb-1 ${th.accent}`}>
                {isArabic ? 'اشتراكات Viorik' : 'MEMBERSHIP TIERS'}
              </p>
              <h2 className={`font-display text-2xl font-extrabold mb-1 ${th.textPrimary}`}>
                VIORIK VIP PASS
              </h2>
              <p className={`text-xs mb-5 ${th.textMuted}`}>
                {isArabic ? 'اشتراك فخم بـ 2$ فقط للشهر' : 'Lossless studio audio for $2.00 / month'}
              </p>

              <div className={`rounded-3xl border p-5 shadow-xl ${th.vipCard}`}>
                <div className="flex items-center justify-between mb-6">
                  <span className={`text-[10px] tracking-widest font-semibold ${th.accent}`}>
                    VIORIK PASS
                  </span>
                  <span
                    className={`px-3 py-1 rounded-full text-[10px] font-bold border ${
                      isVip
                        ? 'bg-purple-600 border-purple-400 text-white'
                        : th.vipPillIdle
                    }`}
                  >
                    {isVip ? (isArabic ? 'VIP مفعل' : 'ACTIVE VIP') : isArabic ? 'مجاني' : 'FREE TIER'}
                  </span>
                </div>

                <p className={`font-mono tracking-widest text-xs mb-6 ${th.textSecondary}`} dir="ltr">
                  VIORIK-VIP-2026-99
                </p>

                <div className="flex items-center justify-between gap-3">
                  <div>
                    <p className={`text-[10px] ${th.textMuted}`}>
                      {isArabic ? 'سعر الاشتراك' : 'MONTHLY DUES'}
                    </p>
                    <p className={`text-xl font-extrabold ${th.textPrimary}`}>
                      $2.00 / {isArabic ? 'شهر' : 'mo'}
                    </p>
                  </div>
                  <button
                    type="button"
                    onClick={isVip ? onCancelVip : onSubscribeVip}
                    className="px-4 py-2.5 rounded-2xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-bold transition-colors whitespace-nowrap shrink-0"
                  >
                    {isVip
                      ? isArabic
                        ? 'إلغاء'
                        : 'Cancel'
                      : isArabic
                        ? 'اشترك بـ $2'
                        : 'Subscribe $2'}
                  </button>
                </div>
              </div>
            </div>

          {/* TAB 4: SETTINGS SCREEN (Physical Slot 4: order-4, far right) */}
          <div
            data-testid="screen-settings"
            dir={isArabic ? 'rtl' : 'ltr'}
            aria-hidden={activeTab !== 'settings'}
            className={`order-4 relative w-full h-full shrink-0 overflow-hidden ${settingsBg} ${
              activeTab === 'settings' ? 'pointer-events-auto' : 'pointer-events-none'
            }`}
          >
              {settingsSubPage !== 'main' &&
                (settingsSubSwipeX > 0 ||
                  (isArabic && settingsSubSwipeX < 0) ||
                  settingsSubSettling === 'pop-right' ||
                  settingsSubSettling === 'pop-left' ||
                  settingsSubSettling === 'cancel-right' ||
                  (isArabic && settingsSubSettling === 'cancel-left')) &&
                (() => {
                  const isLeftOrigin =
                    settingsSubSwipeX < 0 ||
                    settingsSubSettling === 'pop-left' ||
                    settingsSubSettling === 'cancel-left';
                  const parentOffsetCss = isLeftOrigin
                    ? `calc(100% + ${settingsSubSwipeX}px)`
                    : `calc(-100% + ${settingsSubSwipeX}px)`;
                  const shouldAnimateSubSwipe = !isSettingsSubSwiping && settingsSubSettling !== 'none';
                  return (
                    <div
                      data-testid="settings-swipe-parent-preview"
                      aria-hidden="true"
                      className={`absolute inset-0 overflow-y-auto overflow-x-hidden no-scrollbar px-4 pt-3 pb-40 pointer-events-none ${settingsBg}`}
                      style={{
                        transform: `translate3d(${parentOffsetCss}, 0, 0)`,
                        transition: shouldAnimateSubSwipe
                          ? 'transform 195ms cubic-bezier(0.22, 1, 0.36, 1)'
                          : 'none',
                      }}
                    >
                      {parentSettingsSubPage === 'about'
                        ? renderSettingsAboutView()
                        : renderSettingsMainView()}
                    </div>
                  );
                })()}
              <div
                key={settingsSubPage}
                className={`relative w-full h-full overflow-y-auto overflow-x-hidden touch-pan-y overscroll-x-none no-scrollbar px-4 pt-3 pb-40 ${settingsBg} ${
                  settingsSubPage !== 'main' && settingsSubSwipeX > 0
                    ? 'shadow-[-12px_0_28px_rgba(0,0,0,0.38)]'
                    : settingsSubPage !== 'main' && isArabic && settingsSubSwipeX < 0
                      ? 'shadow-[12px_0_28px_rgba(0,0,0,0.38)]'
                      : ''
                }`}
                style={{
                  transform:
                    settingsSubPage !== 'main' &&
                    (settingsSubSwipeX !== 0 || settingsSubSettling !== 'none')
                      ? `translate3d(${settingsSubSwipeX}px, 0, 0)`
                      : undefined,
                  transition:
                    !isSettingsSubSwiping && settingsSubSettling !== 'none'
                      ? 'transform 195ms cubic-bezier(0.22, 1, 0.36, 1)'
                      : 'none',
                }}
              >
              {settingsSubPage === 'main' && renderSettingsMainView()}

              {/* AUDIO SETTINGS SUBPAGE */}
              {settingsSubPage === 'audio' && (
                <div data-testid="settings-audio-page">
                  <button
                    type="button"
                    onClick={() => setSettingsSubPage('main')}
                    className={`flex items-center gap-1.5 text-xs font-bold mb-2 py-1 ${th.accent}`}
                  >
                    <ArrowLeft className={`w-3.5 h-3.5 ${isArabic ? 'rotate-180' : ''}`} />
                    <span>{isArabic ? 'رجوع' : 'Back'}</span>
                  </button>
                  <div className="flex items-center justify-between gap-2 mb-4">
                    <div className="flex items-center gap-2.5 min-w-0">
                      <div className={`w-8 h-8 shrink-0 rounded-xl border flex items-center justify-center ${th.iconWellAlt}`}>
                        <Volume2 className="w-4 h-4" />
                      </div>
                      <h3 className={`text-base font-extrabold truncate ${th.textPrimary}`}>
                        {isArabic ? 'إعدادات التشغيل والصوت' : 'Playback & Audio'}
                      </h3>
                    </div>
                    {onToggleMasteringBypass && (
                      <button
                        type="button"
                        data-testid="mastering-ab-toggle"
                        onClick={onToggleMasteringBypass}
                        className={`px-2.5 py-1.5 rounded-xl text-[10px] font-bold border transition-colors shrink-0 ${
                          !isMasteringBypass
                            ? 'bg-purple-600 border-purple-500 text-white'
                            : th.chipIdle
                        }`}
                      >
                        {!isMasteringBypass
                          ? isArabic
                            ? 'صوت إنستا: مفعّل'
                            : 'Insta Sound: On'
                          : isArabic
                            ? 'الصوت الأصلي'
                            : 'Original Audio'}
                      </button>
                    )}
                  </div>

                  <div className={`rounded-3xl border overflow-hidden divide-y ${th.card} ${th.divide}`}>
                    {/* Audio Frequency (432 Hz / 440 Hz) */}
                    <div className="p-3.5">
                      <p className={`text-xs font-bold mb-2.5 ${th.textPrimary}`}>
                        {isArabic ? 'التردد الصوتي (Frequency)' : 'Audio Frequency'}
                      </p>
                      <div className="flex flex-wrap gap-2" dir="ltr">
                        {qualities.map((q) => {
                          const selected = audioQuality === q;
                          return (
                            <button
                              key={q}
                              type="button"
                              data-testid={`freq-option-${q}`}
                              onClick={() => onChangeQuality(q)}
                              className={`px-4 py-1.5 rounded-xl text-[11px] font-bold border transition-colors ${
                                selected
                                  ? 'bg-purple-600 border-purple-500 text-white'
                                  : th.chipIdle
                              }`}
                            >
                              {formatAudioFrequency(q)}
                            </button>
                          );
                        })}
                      </div>
                    </div>

                    {/* Environment Presets */}
                    <div className="p-3.5">
                      <p className={`text-xs font-bold mb-2.5 ${th.textPrimary}`}>
                        {isArabic ? 'بيئة الصوت (Environment)' : 'Environment'}
                      </p>
                      <div className="flex flex-wrap gap-1.5">
                        {eqPresets.map((preset) => {
                          const selected = equalizerPreset === preset.id;
                          return (
                            <button
                              key={preset.id}
                              type="button"
                              onClick={() => onChangeEqualizer(preset.id)}
                              className={`px-3 py-1.5 rounded-xl text-[11px] font-bold border transition-colors ${
                                selected
                                  ? 'bg-purple-600 border-purple-500 text-white'
                                  : th.chipIdle
                              }`}
                            >
                              {isArabic ? preset.ar : preset.en}
                            </button>
                          );
                        })}
                      </div>
                    </div>

                    {/* Speed Control (السرعة) - right under Environment */}
                    <div className="p-3.5" dir="ltr">
                      <div className="flex items-center justify-between mb-2">
                        <span
                          className={`text-xs font-mono font-bold ${th.accent}`}
                          data-testid="speed-value"
                        >
                          {formatMultiplier(speedRate)}
                        </span>
                        <span className={`text-xs font-bold ${th.textPrimary}`}>
                          {isArabic ? 'السرعة' : 'Speed'}
                        </span>
                      </div>
                      <div className="flex items-center gap-2.5">
                        <button
                          type="button"
                          onClick={() => onChangeSpeed(stepMultiplier(speedRate, 0.01, 0.5, 1.5))}
                          className={`w-8 h-8 shrink-0 rounded-full border flex items-center justify-center ${th.chipIdle}`}
                          aria-label="Increase speed by 0.01"
                        >
                          <Plus className="w-3.5 h-3.5" />
                        </button>
                        <input
                          type="range"
                          dir="rtl"
                          min={0.5}
                          max={1.5}
                          step={0.01}
                          value={speedRate}
                          onChange={(e) => onChangeSpeed(Number(Number(e.target.value).toFixed(2)))}
                          style={{
                            background: `linear-gradient(to left, #a855f7 0%, #a855f7 ${((speedRate - 0.5) / 1.0) * 100}%, ${th.inactiveTrack} ${((speedRate - 0.5) / 1.0) * 100}%, ${th.inactiveTrack} 100%)`,
                          }}
                          className="mf-slider flex-1"
                          aria-label="Speed slider"
                        />
                        <button
                          type="button"
                          onClick={() => onChangeSpeed(stepMultiplier(speedRate, -0.01, 0.5, 1.5))}
                          className={`w-8 h-8 shrink-0 rounded-full border flex items-center justify-center ${th.chipIdle}`}
                          aria-label="Decrease speed by 0.01"
                        >
                          <Minus className="w-3.5 h-3.5" />
                        </button>
                      </div>
                    </div>

                    {/* Reverb Control (الصدى) - right under Speed */}
                    <div className="p-3.5" dir="ltr">
                      <div className="flex items-center justify-between mb-2">
                        <span
                          className={`text-xs font-mono font-bold ${th.accent}`}
                          data-testid="reverb-value"
                        >
                          {formatMultiplier(reverbMultiplier)}
                        </span>
                        <span className={`text-xs font-bold ${th.textPrimary}`}>
                          {isArabic ? 'الصدى' : 'Reverb'}
                        </span>
                      </div>
                      <div className="flex items-center gap-2.5">
                        <button
                          type="button"
                          onClick={() =>
                            onChangeReverb(stepMultiplier(reverbMultiplier, 0.01, 0.0, 2.0))
                          }
                          className={`w-8 h-8 shrink-0 rounded-full border flex items-center justify-center ${th.chipIdle}`}
                          aria-label="Increase reverb by 0.01"
                        >
                          <Plus className="w-3.5 h-3.5" />
                        </button>
                        <input
                          type="range"
                          dir="rtl"
                          min={0.0}
                          max={2.0}
                          step={0.01}
                          value={reverbMultiplier}
                          onChange={(e) => onChangeReverb(Number(Number(e.target.value).toFixed(2)))}
                          style={{
                            background: `linear-gradient(to left, #a855f7 0%, #a855f7 ${(reverbMultiplier / 2.0) * 100}%, ${th.inactiveTrack} ${(reverbMultiplier / 2.0) * 100}%, ${th.inactiveTrack} 100%)`,
                          }}
                          className="mf-slider flex-1"
                          aria-label="Reverb slider"
                        />
                        <button
                          type="button"
                          onClick={() =>
                            onChangeReverb(stepMultiplier(reverbMultiplier, -0.01, 0.0, 2.0))
                          }
                          className={`w-8 h-8 shrink-0 rounded-full border flex items-center justify-center ${th.chipIdle}`}
                          aria-label="Decrease reverb by 0.01"
                        >
                          <Minus className="w-3.5 h-3.5" />
                        </button>
                      </div>
                    </div>

                    {/* SoundAlive-inspired 9-Band Vertical Graphic Equalizer (المعادل الصوتي) */}
                    <div className="p-3.5" data-testid="manual-equalizer-section">
                      <div className="flex items-center justify-between mb-2.5">
                        <div className="flex items-center gap-2">
                          <span className={`text-xs font-bold ${th.textPrimary}`}>
                            {isArabic ? 'المعادل الصوتي (Equalizer)' : 'Equalizer'}
                          </span>
                          {activeEqBandIdx !== null && (
                            <span
                              className={`text-[10px] font-mono font-bold px-1.5 py-0.5 rounded bg-purple-600/20 ${th.accent}`}
                            >
                              {EQ_BAND_FREQUENCIES[activeEqBandIdx]} · {formatEqDb(eqBands[activeEqBandIdx] ?? 0)}
                            </span>
                          )}
                        </div>
                        <button
                          type="button"
                          onClick={onResetEqBands}
                          data-testid="eq-reset-button"
                          className={`px-2.5 py-1 rounded-lg text-[10px] font-bold border transition-colors ${th.chipIdle}`}
                        >
                          {isArabic ? 'إعادة ضبط' : 'Reset'}
                        </button>
                      </div>

                      {/* EQ Profile Presets */}
                      <div className="flex flex-wrap gap-1.5 mb-3">
                        {eqProfiles.map((profile) => {
                          const selected = eqProfile === profile.id;
                          return (
                            <button
                              key={profile.id}
                              type="button"
                              data-testid={`eq-profile-${profile.id}`}
                              onClick={() => onSelectEqProfile(profile.id)}
                              className={`px-2.5 py-1 rounded-xl text-[11px] font-bold border transition-colors ${
                                selected
                                  ? 'bg-purple-600 border-purple-500 text-white'
                                  : th.chipIdle
                              }`}
                            >
                              {isArabic ? profile.ar : profile.en}
                            </button>
                          );
                        })}
                      </div>

                      {/* 9-Band Ordered Vertical Sliders (63 -> 16k, -12dB..+12dB) */}
                      <div
                        dir="ltr"
                        className={`rounded-2xl border px-2.5 pt-3 pb-2.5 select-none ${
                          isDark
                            ? 'bg-[#07050b]/80 border-purple-500/20'
                            : 'bg-[#faf7ff] border-purple-200/80'
                        }`}
                      >
                        <div className="flex items-stretch gap-1.5">
                          <div className="flex-1 relative">
                            {/* Horizontal dB Grid Lines (+12, +6, 0, -6, -12) */}
                            <div className="absolute inset-x-0 top-1.5 bottom-5 pointer-events-none flex flex-col justify-between">
                              {[12, 6, 0, -6, -12].map((lvl) => (
                                <div
                                  key={lvl}
                                  className={`w-full ${
                                    lvl === 0
                                      ? isDark
                                        ? 'border-t border-purple-400/35'
                                        : 'border-t border-purple-400/50'
                                      : isDark
                                        ? 'border-t border-white/10'
                                        : 'border-t border-purple-900/10'
                                  }`}
                                />
                              ))}
                            </div>

                            {/* 9 Vertical Columns */}
                            <div className="grid grid-cols-9 gap-0.5 relative z-10">
                              {EQ_BAND_FREQUENCIES.map((freqLabel, idx) => {
                                const val = eqBands[idx] ?? 0;
                                const pct = ((val + 12) / 24) * 100;
                                const isActive = activeEqBandIdx === idx;
                                const handleBandPointer = (
                                  el: HTMLDivElement,
                                  clientY: number
                                ) => {
                                  const rect = el.getBoundingClientRect();
                                  const clampedRatio = Math.max(
                                    0,
                                    Math.min(1, (rect.bottom - clientY) / rect.height)
                                  );
                                  const rawDb = -12 + clampedRatio * 24;
                                  const snappedDb = stepEqBand(Math.round(rawDb * 2) / 2, 0);
                                  onChangeEqBand(idx, snappedDb);
                                };

                                return (
                                  <div
                                    key={freqLabel}
                                    className="flex flex-col items-center"
                                  >
                                    <div
                                      role="slider"
                                      tabIndex={0}
                                      aria-label={`${freqLabel} Hz equalizer band`}
                                      aria-valuemin={-12}
                                      aria-valuemax={12}
                                      aria-valuenow={val}
                                      data-testid={`eq-band-slider-${idx}`}
                                      onKeyDown={(e) => {
                                        if (e.key === 'ArrowUp' || e.key === 'ArrowRight') {
                                          e.preventDefault();
                                          onChangeEqBand(idx, stepEqBand(val, 0.5));
                                        } else if (e.key === 'ArrowDown' || e.key === 'ArrowLeft') {
                                          e.preventDefault();
                                          onChangeEqBand(idx, stepEqBand(val, -0.5));
                                        }
                                      }}
                                      onPointerDown={(e) => {
                                        eqBandDragRef.current = {
                                          pointerId: e.pointerId,
                                          startX: e.clientX,
                                          startY: e.clientY,
                                          committedVertical: false,
                                          aborted: false,
                                        };
                                      }}
                                      onPointerMove={(e) => {
                                        const st = eqBandDragRef.current;
                                        if (!st || st.pointerId !== e.pointerId || st.aborted) return;
                                        const dx = e.clientX - st.startX;
                                        const dy = e.clientY - st.startY;
                                        if (!st.committedVertical) {
                                          if (Math.abs(dy) >= 4 && Math.abs(dy) >= Math.abs(dx)) {
                                            st.committedVertical = true;
                                            setActiveEqBandIdx(idx);
                                            try {
                                              e.currentTarget.setPointerCapture(e.pointerId);
                                            } catch {
                                              // Ignore
                                            }
                                          } else {
                                            return;
                                          }
                                        }
                                        if ((e.buttons & 1) === 1 || e.pointerType === 'touch') {
                                          handleBandPointer(e.currentTarget, e.clientY);
                                        }
                                      }}
                                      onPointerUp={(e) => {
                                        const st = eqBandDragRef.current;
                                        eqBandDragRef.current = null;
                                        if (st && st.pointerId === e.pointerId && !st.aborted && !st.committedVertical) {
                                          const dist = Math.hypot(e.clientX - st.startX, e.clientY - st.startY);
                                          if (dist < 6) {
                                            handleBandPointer(e.currentTarget, e.clientY);
                                          }
                                        }
                                        setActiveEqBandIdx(null);
                                      }}
                                      onPointerCancel={() => {
                                        eqBandDragRef.current = null;
                                        setActiveEqBandIdx(null);
                                      }}
                                      className="relative h-28 w-full flex justify-center cursor-ns-resize touch-none py-1.5"
                                    >
                                      {/* Vertical rail */}
                                      <div
                                        className={`w-[3px] h-full rounded-full relative overflow-hidden ${
                                          isDark ? 'bg-purple-500/20' : 'bg-purple-200'
                                        }`}
                                      >
                                        <div
                                          className="absolute bottom-0 inset-x-0 rounded-full bg-gradient-to-t from-purple-700 via-purple-500 to-purple-400"
                                          style={{ height: `${pct}%` }}
                                        />
                                      </div>
                                      {/* Thumb */}
                                      <div
                                        className={`absolute w-3.5 h-3.5 rounded-full bg-purple-500 border-2 border-white shadow-md transition-transform ${
                                          isActive ? 'scale-125' : 'scale-100'
                                        }`}
                                        style={{
                                          bottom: `calc(${pct}% - 7px)`,
                                          willChange: 'transform',
                                        }}
                                      />
                                    </div>
                                    <span
                                      className={`mt-1 text-[10px] font-mono font-semibold ${
                                        isActive ? th.accent : th.textMuted
                                      }`}
                                    >
                                      {freqLabel}
                                    </span>
                                  </div>
                                );
                              })}
                            </div>
                          </div>

                          {/* Right dB Scale */}
                          <div
                            className={`flex flex-col justify-between text-[9px] font-mono py-0.5 pb-5 pl-0.5 shrink-0 ${th.textMuted}`}
                          >
                            <span>+12dB</span>
                            <span>0dB</span>
                            <span>-12dB</span>
                          </div>
                        </div>
                      </div>
                    </div>

                    {/* Sleep Timer */}
                    <div className="p-3.5">
                      <div className="flex items-center justify-between mb-2">
                        <span className={`text-xs font-bold ${th.textPrimary}`}>
                          {isArabic ? 'مؤقت النوم' : 'Sleep Timer'}
                        </span>
                        <span className={`text-xs font-mono font-bold ${th.accent}`}>
                          {sleepTimerMin === null
                            ? isArabic
                              ? 'متوقف'
                              : 'Off'
                            : `${sleepTimerMin} min`}
                        </span>
                      </div>
                      <div className="flex flex-wrap gap-1.5">
                        {[null, 15, 30, 45, 60].map((mins) => {
                          const selected = sleepTimerMin === mins;
                          return (
                            <button
                              key={String(mins)}
                              type="button"
                              onClick={() => onChangeSleepTimer(mins)}
                              className={`px-3 py-1.5 rounded-xl text-[11px] font-bold border transition-colors ${
                                selected
                                  ? 'bg-purple-600 border-purple-500 text-white'
                                  : th.chipBtnIdle
                              }`}
                            >
                              {mins === null ? (isArabic ? 'إيقاف' : 'Off') : `${mins} min`}
                            </button>
                          );
                        })}
                      </div>
                    </div>
                  </div>
                </div>
              )}

              {/* STORAGE SUBPAGE */}
              {settingsSubPage === 'storage' && (
                <div data-testid="settings-storage-page">
                  <button
                    type="button"
                    onClick={() => setSettingsSubPage('main')}
                    className={`flex items-center gap-1.5 text-xs font-bold mb-3 ${th.accent}`}
                  >
                    <ArrowLeft className={`w-3.5 h-3.5 ${isArabic ? 'rotate-180' : ''}`} />
                    <span>{isArabic ? 'رجوع' : 'Back'}</span>
                  </button>
                  <div className={`rounded-3xl border divide-y ${th.card} ${th.divide}`}>
                    <div className="p-4 flex items-center justify-between">
                      <div>
                        <p className={`text-xs font-bold ${th.textPrimary}`}>
                          {isArabic ? 'مسح ذاكرة التخزين المؤقت' : 'Clear Audio Cache'}
                        </p>
                        <p className={`text-[11px] mt-0.5 ${th.textMuted}`}>
                          {cacheCleared
                            ? isArabic
                              ? 'تم تفريغ الكاش بنجاح'
                              : 'Cache cleared'
                            : '248.5 MB'}
                        </p>
                      </div>
                      <button
                        type="button"
                        onClick={() => setCacheCleared(true)}
                        className={`px-3 py-1.5 rounded-xl border text-xs font-bold ${
                          isDark
                            ? 'bg-purple-600/25 border-purple-500/30 text-white'
                            : 'bg-purple-600 border-purple-500 text-white'
                        }`}
                      >
                        {cacheCleared ? (isArabic ? 'تم' : 'Cleared') : isArabic ? 'مسح' : 'Clear'}
                      </button>
                    </div>
                    <div className="p-4 flex items-center justify-between">
                      <div className="flex items-center gap-2">
                        <Wifi className={`w-4 h-4 ${th.accent}`} />
                        <span className={`text-xs font-bold ${th.textPrimary}`}>
                          {isArabic ? 'توفير البيانات' : 'Cellular Data Saver'}
                        </span>
                      </div>
                      <button
                        type="button"
                        onClick={() => setDataSaver((v) => !v)}
                        className={`px-3 py-1 rounded-full text-[11px] font-bold ${
                          dataSaver ? 'bg-purple-600 text-white' : th.pillIdle
                        }`}
                      >
                        {dataSaver ? 'ON' : 'OFF'}
                      </button>
                    </div>
                  </div>
                </div>
              )}

              {/* APPEARANCE SUBPAGE */}
              {settingsSubPage === 'appearance' && (
                <div data-testid="settings-appearance-page">
                  <button
                    type="button"
                    onClick={() => setSettingsSubPage('main')}
                    className={`flex items-center gap-1.5 text-xs font-bold mb-3 ${th.accent}`}
                  >
                    <ArrowLeft className={`w-3.5 h-3.5 ${isArabic ? 'rotate-180' : ''}`} />
                    <span>{isArabic ? 'رجوع' : 'Back'}</span>
                  </button>
                  <div className={`rounded-3xl border divide-y ${th.card} ${th.divide}`}>
                    <div className="p-4">
                      <div className="flex items-center justify-between gap-2 mb-2.5">
                        <p className={`text-xs font-bold ${th.textPrimary}`}>
                          {isArabic ? 'مظهر التطبيق' : 'App Theme'}
                        </p>
                        {themePreference === 'system' && (
                          <span className={`text-[10px] font-medium ${th.accent}`}>
                            {isArabic
                              ? isDark
                                ? 'داكن (النظام)'
                                : 'أبيض (النظام)'
                              : isDark
                                ? 'Dark (System)'
                                : 'Light (System)'}
                          </span>
                        )}
                      </div>
                      <div className="grid grid-cols-3 gap-2">
                        {[
                          { id: 'system' as const, ar: 'النظام', en: 'System' },
                          { id: 'light' as const, ar: 'فاتح', en: 'Light' },
                          { id: 'dark' as const, ar: 'داكن', en: 'Dark' },
                        ].map((t) => (
                          <button
                            key={t.id}
                            type="button"
                            onClick={() => onChangeThemePreference(t.id)}
                            data-testid={`theme-option-${t.id}`}
                            className={`py-2 rounded-xl text-[11px] font-bold border transition-colors ${
                              themePreference === t.id
                                ? 'bg-purple-600 border-purple-500 text-white'
                                : th.chipBtnIdle
                            }`}
                          >
                            {isArabic ? t.ar : t.en}
                          </button>
                        ))}
                      </div>
                    </div>

                    <div className="p-4">
                      <div className="flex items-center justify-between gap-2 mb-2.5">
                        <span className={`text-xs font-bold ${th.textPrimary}`}>
                          {isArabic ? 'لغة التطبيق' : 'App Language'}
                        </span>
                        {languagePreference === 'system' && (
                          <span className={`text-[10px] font-medium ${th.accent}`}>
                            {isArabic ? 'حسب الهاتف' : 'Device Default'}
                          </span>
                        )}
                      </div>
                      <div className="grid grid-cols-3 gap-2">
                        {[
                          { id: 'system' as const, ar: 'النظام', en: 'System' },
                          { id: 'ar' as const, ar: 'العربية', en: 'العربية' },
                          { id: 'en' as const, ar: 'English', en: 'English' },
                        ].map((lang) => (
                          <button
                            key={lang.id}
                            type="button"
                            onClick={() => onChangeLanguagePreference(lang.id)}
                            data-testid={`lang-option-${lang.id}`}
                            className={`py-2 rounded-xl text-[11px] font-bold border transition-colors ${
                              languagePreference === lang.id
                                ? 'bg-purple-600 border-purple-500 text-white'
                                : th.chipBtnIdle
                            }`}
                          >
                            {isArabic ? lang.ar : lang.en}
                          </button>
                        ))}
                      </div>
                    </div>
                  </div>
                </div>
              )}

              {/* NOTIFICATIONS SUBPAGE */}
              {settingsSubPage === 'notifications' && (
                <div data-testid="settings-notifications-page">
                  <button
                    type="button"
                    onClick={() => setSettingsSubPage('main')}
                    className={`flex items-center gap-1.5 text-xs font-bold mb-3 ${th.accent}`}
                  >
                    <ArrowLeft className={`w-3.5 h-3.5 ${isArabic ? 'rotate-180' : ''}`} />
                    <span>{isArabic ? 'رجوع' : 'Back'}</span>
                  </button>
                  <div className={`rounded-3xl border divide-y ${th.card} ${th.divide}`}>
                    <div className="p-4 flex items-center justify-between">
                      <span className={`text-xs font-bold ${th.textPrimary}`}>
                        {isArabic ? 'إشعارات الإصدارات الجديدة' : 'New Release Alerts'}
                      </span>
                      <button
                        type="button"
                        onClick={() => setNewReleasesAlert((v) => !v)}
                        className={`px-3 py-1 rounded-full text-[11px] font-bold ${
                          newReleasesAlert ? 'bg-purple-600 text-white' : th.pillIdle
                        }`}
                      >
                        {newReleasesAlert ? 'ON' : 'OFF'}
                      </button>
                    </div>
                    <div className="p-4 flex items-center justify-between">
                      <span className={`text-xs font-bold ${th.textPrimary}`}>
                        {isArabic ? 'خصوصية نشاط الاستماع' : 'Listening Activity'}
                      </span>
                      <button
                        type="button"
                        onClick={() => setPrivacyActivity((v) => !v)}
                        className={`px-3 py-1 rounded-full text-[11px] font-bold ${
                          privacyActivity ? 'bg-purple-600 text-white' : th.pillIdle
                        }`}
                      >
                        {privacyActivity ? 'ON' : 'OFF'}
                      </button>
                    </div>
                  </div>
                </div>
              )}

              {/* ABOUT SUBPAGE */}
              {settingsSubPage === 'about' && renderSettingsAboutView()}

              {settingsSubPage === 'privacy' && (
                <div>
                  <button
                    type="button"
                    onClick={() => setSettingsSubPage('about')}
                    className={`flex items-center gap-1.5 text-xs font-bold mb-3 ${th.accent}`}
                  >
                    <ArrowLeft className={`w-3.5 h-3.5 ${isArabic ? 'rotate-180' : ''}`} />
                    <span>{isArabic ? 'رجوع' : 'Back'}</span>
                  </button>
                  <div className={`rounded-3xl border p-4 space-y-3 text-xs leading-relaxed ${th.card} ${th.textSecondary}`}>
                    <p className={`font-bold ${th.accent}`}>
                      {isArabic ? 'حماية الملفات الصوتية المحلية' : 'Local Audio Files Protection'}
                    </p>
                    <p>
                      {isArabic
                        ? 'جميع الملفات الصوتية المستوردة من هاتفك تبقى محلية 100% ولا يتم رفعها لأي خادم خارجي.'
                        : 'All audio files imported from your device stay 100% local and are never uploaded.'}
                    </p>
                    <p className={`font-bold pt-1 ${th.accent}`}>
                      {isArabic ? 'الدعم الرسمي' : 'Official Support'}
                    </p>
                    <p className="font-mono" dir="ltr">
                      viorik.audio@outlook.sa
                    </p>
                  </div>
                </div>
              )}

              {settingsSubPage === 'support' && (
                <div data-testid="settings-support-page">
                  <button
                    type="button"
                    onClick={() => setSettingsSubPage('about')}
                    className={`flex items-center gap-1.5 text-xs font-bold mb-3 ${th.accent}`}
                  >
                    <ArrowLeft className={`w-3.5 h-3.5 ${isArabic ? 'rotate-180' : ''}`} />
                    <span>{isArabic ? 'رجوع' : 'Back'}</span>
                  </button>
                  <form
                    onSubmit={(e) => {
                      e.preventDefault();
                      if (!supportSubject.trim()) return;
                      setSupportSent(true);
                      setTimeout(() => {
                        setSupportSent(false);
                        setSupportSubject('');
                        setSupportMessage('');
                        setSettingsSubPage('about');
                      }, 1600);
                    }}
                    className={`rounded-3xl border p-4 space-y-3 ${th.card}`}
                  >
                    {supportSent ? (
                      <p className={`text-center text-xs font-bold py-6 ${th.accent}`}>
                        {isArabic ? 'تم إرسال التذكرة بنجاح' : 'Support Ticket Sent'}
                      </p>
                    ) : (
                      <>
                        <input
                          type="text"
                          value={supportSubject}
                          onChange={(e) => setSupportSubject(e.target.value)}
                          placeholder={isArabic ? 'الموضوع...' : 'Subject...'}
                          className={`w-full rounded-xl border px-3 py-2 text-xs ${th.input}`}
                        />
                        <textarea
                          rows={3}
                          value={supportMessage}
                          onChange={(e) => setSupportMessage(e.target.value)}
                          placeholder={isArabic ? 'التفاصيل...' : 'Details...'}
                          className={`w-full rounded-xl border px-3 py-2 text-xs ${th.input}`}
                        />
                        <button
                          type="submit"
                          className="w-full py-2.5 rounded-xl bg-purple-600 text-xs font-bold text-white"
                        >
                          {isArabic ? 'إرسال' : 'Submit'}
                        </button>
                      </>
                    )}
                  </form>
                </div>
              )}
              </div>
          </div>
          </div>
        </div>
      )}

      {/* FLOATING WATER-DROPLET MINI PLAYER ORB (120 FPS glide + portal edge wrap) */}
      {!isScreenLocked && !isFullPlayerOpen && currentTrack && (() => {
        const handleOrbPointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
          if ((e.target as HTMLElement).closest('[data-orb-expand="true"]')) return;
          const arena = orbArenaRef.current;
          if (!arena) return;
          stopDropletRaf();
          const w = arena.clientWidth;
          const h = arena.clientHeight;
          const baseState = dropletRef.current;
          const rawPos =
            baseState.phase !== 'idle' || orbPos
              ? {
                  x: baseState.phase === 'idle' && orbPos ? orbPos.x : baseState.x,
                  y: baseState.phase === 'idle' && orbPos ? orbPos.y : baseState.y,
                }
              : clampOrbPosition(
                  w - orbSize - 10,
                  h - orbSize - 8,
                  w,
                  h,
                  orbSize,
                  orbRestInsets
                );
          const currentPos = clampOrbPosition(
            rawPos.x,
            rawPos.y,
            w,
            h,
            orbSize,
            orbRestInsets
          );
          const now = performance.now();
          try {
            e.currentTarget.setPointerCapture(e.pointerId);
          } catch {
            // Ignore synthetic capture failures
          }
          dropletRef.current = {
            x: currentPos.x,
            y: currentPos.y,
            vx: 0,
            vy: 0,
            dirX: baseState.dirX,
            dirY: baseState.dirY,
            phase: 'drag',
          };
          dragRef.current = {
            active: true,
            pointerId: e.pointerId,
            startX: e.clientX,
            startY: e.clientY,
            prevClientX: e.clientX,
            prevClientY: e.clientY,
            lastX: e.clientX,
            lastY: e.clientY,
            lastTime: now,
            lastMotionAt: now,
            vx: 0,
            vy: 0,
            dirX: baseState.dirX,
            dirY: baseState.dirY,
            accumDx: 0,
            accumDy: 0,
            hasVel: false,
            moved: false,
          };
        };

        const handleOrbPointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
          const drag = dragRef.current;
          const arena = orbArenaRef.current;
          if (!drag || !drag.active || drag.pointerId !== e.pointerId || !arena) return;
          const now = performance.now();
          const totalDx = e.clientX - drag.startX;
          const totalDy = e.clientY - drag.startY;
          if (Math.hypot(totalDx, totalDy) > 5) {
            drag.moved = true;
          }

          const stepDx = e.clientX - drag.prevClientX;
          const stepDy = e.clientY - drag.prevClientY;
          drag.prevClientX = e.clientX;
          drag.prevClientY = e.clientY;

          drag.accumDx += stepDx;
          drag.accumDy += stepDy;
          const accumDist = Math.hypot(drag.accumDx, drag.accumDy);
          if (accumDist >= 4) {
            const rawDirX = drag.accumDx / accumDist;
            const rawDirY = drag.accumDy / accumDist;
            const blendX = drag.dirX * 0.45 + rawDirX * 0.55;
            const blendY = drag.dirY * 0.45 + rawDirY * 0.55;
            const bMag = Math.hypot(blendX, blendY);
            if (bMag > 1e-4) {
              drag.dirX = blendX / bMag;
              drag.dirY = blendY / bMag;
            }
            drag.accumDx = 0;
            drag.accumDy = 0;
          }

          const segDx = e.clientX - drag.lastX;
          const segDy = e.clientY - drag.lastY;
          const segDist = Math.hypot(segDx, segDy);
          const dtS = Math.max(0.004, (now - drag.lastTime) / 1000);

          if (segDist >= 2.5) {
            const instVx = segDx / dtS;
            const instVy = segDy / dtS;
            if (!drag.hasVel) {
              drag.vx = instVx;
              drag.vy = instVy;
              drag.hasVel = true;
            } else {
              drag.vx = drag.vx * 0.4 + instVx * 0.6;
              drag.vy = drag.vy * 0.4 + instVy * 0.6;
            }
            drag.lastX = e.clientX;
            drag.lastY = e.clientY;
            drag.lastTime = now;
            drag.lastMotionAt = now;
          } else if (now - drag.lastMotionAt > 45) {
            drag.vx *= 0.4;
            drag.vy *= 0.4;
          }

          const w = arena.clientWidth;
          const h = arena.clientHeight;
          const clamped = clampOrbPosition(
            dropletRef.current.x + stepDx,
            dropletRef.current.y + stepDy,
            w,
            h,
            orbSize,
            orbRestInsets
          );

          const nextState: DropletState = {
            x: clamped.x,
            y: clamped.y,
            vx: drag.vx * 0.45,
            vy: drag.vy * 0.45,
            dirX: drag.dirX,
            dirY: drag.dirY,
            phase: 'drag',
          };
          dropletRef.current = nextState;
          applyDropletDom(nextState);
        };

        const handleOrbPointerUp = (e: React.PointerEvent<HTMLDivElement>) => {
          const drag = dragRef.current;
          const arena = orbArenaRef.current;
          if (!drag || drag.pointerId !== e.pointerId) return;
          if (e.currentTarget.hasPointerCapture(e.pointerId)) {
            try {
              e.currentTarget.releasePointerCapture(e.pointerId);
            } catch {
              // Ignore
            }
          }
          const wasMoved = drag.moved;
          const now = performance.now();
          const pausedBeforeRelease = now - drag.lastMotionAt > 65;
          const rawVx = pausedBeforeRelease ? 0 : drag.vx;
          const rawVy = pausedBeforeRelease ? 0 : drag.vy;
          const lastDirX = drag.dirX;
          const lastDirY = drag.dirY;
          dragRef.current = null;

          if (!wasMoved || !arena) {
            if (arena) {
              const settled = clampOrbPosition(
                dropletRef.current.x,
                dropletRef.current.y,
                arena.clientWidth,
                arena.clientHeight,
                orbSize,
                orbRestInsets
              );
              const idleState: DropletState = {
                x: settled.x,
                y: settled.y,
                vx: 0,
                vy: 0,
                dirX: lastDirX,
                dirY: lastDirY,
                phase: 'idle',
              };
              dropletRef.current = idleState;
              applyDropletDom(idleState);
              setOrbPos(settled);
            }
            if (!wasMoved) {
              const tapNow = performance.now();
              if (tapNow - lastOrbTapAtRef.current <= 280) {
                if (orbTapTimerRef.current !== null) {
                  window.clearTimeout(orbTapTimerRef.current);
                  orbTapTimerRef.current = null;
                }
                lastOrbTapAtRef.current = 0;
                openFullPlayerAt(e.clientX, e.clientY);
              } else {
                lastOrbTapAtRef.current = tapNow;
                if (orbTapTimerRef.current !== null) {
                  window.clearTimeout(orbTapTimerRef.current);
                }
                orbTapTimerRef.current = window.setTimeout(() => {
                  orbTapTimerRef.current = null;
                  onPlayPause();
                }, 250);
              }
            }
            return;
          }

          const { vx, vy, speed } = stabilizeDropletVelocity(rawVx, rawVy, 2200);
          const w = arena.clientWidth;
          const h = arena.clientHeight;
          const dirX = speed > 1e-4 ? vx / speed : lastDirX;
          const dirY = speed > 1e-4 ? vy / speed : lastDirY;
          const clamped = clampOrbPosition(
            dropletRef.current.x,
            dropletRef.current.y,
            w,
            h,
            orbSize,
            orbRestInsets
          );

          if (speed >= 55) {
            startDropletMotion({
              x: clamped.x,
              y: clamped.y,
              vx,
              vy,
              dirX,
              dirY,
              phase: 'glide',
            });
          } else {
            const idleState: DropletState = {
              x: clamped.x,
              y: clamped.y,
              vx: 0,
              vy: 0,
              dirX,
              dirY,
              phase: 'idle',
            };
            dropletRef.current = idleState;
            applyDropletDom(idleState);
            setOrbPos(clamped);
          }
        };

        const handleOrbPointerCancel = (e: React.PointerEvent<HTMLDivElement>) => {
          if (dragRef.current?.pointerId === e.pointerId) {
            const lastDirX = dragRef.current.dirX;
            const lastDirY = dragRef.current.dirY;
            dragRef.current = null;
            const arena = orbArenaRef.current;
            if (arena) {
              const settled = clampOrbPosition(
                dropletRef.current.x,
                dropletRef.current.y,
                arena.clientWidth,
                arena.clientHeight,
                orbSize,
                orbRestInsets
              );
              const idleState: DropletState = {
                x: settled.x,
                y: settled.y,
                vx: 0,
                vy: 0,
                dirX: lastDirX,
                dirY: lastDirY,
                phase: 'idle',
              };
              dropletRef.current = idleState;
              applyDropletDom(idleState);
              setOrbPos(settled);
            }
          }
        };

        const renderOrbVisual = () => (
          <>
            {/* Outer Circular Progress Ring */}
            <svg
              width="64"
              height="64"
              viewBox="0 0 64 64"
              className="absolute inset-0 -rotate-90 pointer-events-none"
              aria-hidden="true"
            >
              <circle
                cx="32"
                cy="32"
                r={ringRadius}
                fill={th.orbRingBg}
                fillOpacity="0.96"
                stroke="#a855f7"
                strokeOpacity="0.24"
                strokeWidth="3.5"
              />
              <circle
                cx="32"
                cy="32"
                r={ringRadius}
                fill="none"
                stroke="#a855f7"
                strokeWidth="3.5"
                strokeLinecap="round"
                strokeDasharray={ringCircumference}
                strokeDashoffset={ringDashOffset}
              />
            </svg>

            {/* Inner Water-Droplet Core with Liquid Specular Highlight */}
            <div
              className={`relative overflow-hidden w-[50px] h-[50px] m-[7px] rounded-full bg-gradient-to-br from-purple-500 to-violet-700 flex items-center justify-center text-white transition-shadow ${
                isPlaying
                  ? 'shadow-[0_0_20px_rgba(168,85,247,0.65)]'
                  : 'shadow-[0_4px_14px_rgba(0,0,0,0.45)]'
              }`}
            >
              <span
                aria-hidden="true"
                className="pointer-events-none absolute top-1 left-2 w-5 h-2.5 rounded-full bg-white/35 blur-[1px] -rotate-12"
              />
              <span
                aria-hidden="true"
                className="pointer-events-none absolute inset-0 rounded-full ring-1 ring-inset ring-white/25"
              />
              {isPlaying ? (
                <Pause className="w-5 h-5 fill-current relative z-10" />
              ) : (
                <Play className="w-5 h-5 fill-current translate-x-[1px] relative z-10" />
              )}
            </div>
          </>
        );

        return (
          <div
            ref={orbArenaRef}
            data-testid="orb-safe-arena"
            className="pointer-events-none absolute top-[40px] bottom-[84px] inset-x-[4px] z-[35] overflow-hidden"
          >
            <div
              ref={orbPrimaryRef}
              data-testid="floating-mini-orb"
              data-orb-x={orbPos ? orbPos.x.toFixed(1) : '0'}
              data-orb-y={orbPos ? orbPos.y.toFixed(1) : '0'}
              data-orb-phase="idle"
              style={{
                left: 0,
                top: 0,
                willChange: 'transform',
                touchAction: 'none',
              }}
              onPointerDown={handleOrbPointerDown}
              onPointerMove={handleOrbPointerMove}
              onPointerUp={handleOrbPointerUp}
              onPointerCancel={handleOrbPointerCancel}
              onLostPointerCapture={handleOrbPointerCancel}
              role="button"
              tabIndex={0}
              onKeyDown={(e) => {
                if (e.key === 'Enter' || e.key === ' ') {
                  e.preventDefault();
                  onPlayPause();
                }
              }}
              aria-label={isPlaying ? 'Pause floating player' : 'Play floating player'}
              title={currentTrack.title}
              className="pointer-events-auto absolute z-[35] w-16 h-16 cursor-grab active:cursor-grabbing select-none"
            >
              {renderOrbVisual()}
            </div>

            {/* Interactive Portal Wrap Mirror Clones (rendered only during fast fling wraps inside safe arena) */}
            {[0, 1, 2].map((mirrorIdx) => (
              <div
                key={mirrorIdx}
                ref={(el) => {
                  orbMirrorRefs.current[mirrorIdx] = el;
                  if (el && !el.dataset.initDone) {
                    el.dataset.initDone = '1';
                    el.style.opacity = '0';
                    el.style.pointerEvents = 'none';
                  }
                }}
                aria-hidden="true"
                data-orb-mirror="true"
                style={{
                  left: 0,
                  top: 0,
                  willChange: 'transform',
                  touchAction: 'none',
                }}
                onPointerDown={handleOrbPointerDown}
                onPointerMove={handleOrbPointerMove}
                onPointerUp={handleOrbPointerUp}
                onPointerCancel={handleOrbPointerCancel}
                onLostPointerCapture={handleOrbPointerCancel}
                className="pointer-events-none absolute z-[35] w-16 h-16 cursor-grab active:cursor-grabbing select-none"
              >
                {renderOrbVisual()}
              </div>
            ))}
          </div>
        );
      })()}

      {/* UNIFIED BOTTOM NAVIGATION BAR */}
      {!isScreenLocked && (
        <div className="absolute bottom-3 inset-x-3 z-20" dir="ltr">
          {/* Telegram Bottom Navigation Bar */}
          <nav
            className={`grid grid-cols-4 gap-1 px-2 py-1.5 rounded-[26px] backdrop-blur-md border shadow-xl transition-colors ${th.navBar}`}
            aria-label="Mobile bottom navigation"
          >
            <button
              type="button"
              onClick={() => setActiveTab('subscriptions')}
              aria-label={isArabic ? (isVip ? 'VIP' : '$2 اشتراك') : isVip ? 'VIP' : 'Subscribe $2'}
              className={`relative flex items-center justify-center py-2.5 rounded-2xl transition-colors ${
                activeTab === 'subscriptions' ? th.navActive : th.navIdle
              }`}
            >
              <Sparkles className="w-5 h-5" />
            </button>

            <button
              type="button"
              onClick={() => setActiveTab('home')}
              aria-label={isArabic ? 'الرئيسية' : 'Home'}
              className={`flex items-center justify-center py-2.5 rounded-2xl transition-colors ${
                activeTab === 'home' ? th.navActive : th.navIdle
              }`}
            >
              <Home className="w-5 h-5" />
            </button>

            <button
              type="button"
              onClick={() => setActiveTab('playlists')}
              aria-label={isArabic ? 'القوائم' : 'Playlists'}
              className={`flex items-center justify-center py-2.5 rounded-2xl transition-colors ${
                activeTab === 'playlists' ? th.navActive : th.navIdle
              }`}
            >
              <ListMusic className="w-5 h-5" />
            </button>

            <button
              type="button"
              onClick={handleOpenSettingsTab}
              aria-label={isArabic ? 'الإعدادات' : 'Settings'}
              className={`flex items-center justify-center py-2.5 rounded-2xl transition-colors ${
                activeTab === 'settings' ? th.navActive : th.navIdle
              }`}
            >
              <Settings className="w-5 h-5" />
            </button>
          </nav>
        </div>
      )}

      {/* FULL PLAYER WATER-DROPLET REVEAL & 1:1 FINGER-TRACKED DISMISS OVERLAY */}
      {isFullPlayerOpen && currentTrack && (() => {
        const frameW = phoneFrameRef.current?.clientWidth || 360;
        const frameH = phoneFrameRef.current?.clientHeight || 720;
        const ox = fullPlayerOrigin?.x ?? frameW - 44;
        const oy = fullPlayerOrigin?.y ?? frameH - 124;

        return (
          <>
            <div
              ref={fullPlayerBackdropRef}
              aria-hidden="true"
              className="pointer-events-none absolute inset-0 z-[48] bg-[#0c0716]"
              style={{ opacity: 0 }}
            />
            <div
              ref={fullPlayerModalRef}
              className={`absolute inset-0 z-50 overflow-hidden flex flex-col justify-between p-4 sm:p-6 transition-colors ${th.fullPlayerBg}`}
              style={{
                clipPath: `circle(20px at ${ox.toFixed(1)}px ${oy.toFixed(1)}px)`,
                willChange: 'clip-path',
                touchAction: 'none',
              }}
              onPointerDown={(e) => {
                if ((e.target as HTMLElement).closest('input[type="range"], button')) return;
                fullPlayerDragRef.current = {
                  active: true,
                  pointerId: e.pointerId,
                  startX: e.clientX,
                  startY: e.clientY,
                  lastY: e.clientY,
                  lastTime: performance.now(),
                  vy: 0,
                  verticalLocked: false,
                };
              }}
              onPointerMove={(e) => {
                const drag = fullPlayerDragRef.current;
                if (!drag || !drag.active || drag.pointerId !== e.pointerId) return;
                const rawDx = e.clientX - drag.startX;
                const rawDy = e.clientY - drag.startY;
                if (!drag.verticalLocked) {
                  if (Math.abs(rawDx) >= 8 && Math.abs(rawDx) > Math.abs(rawDy)) {
                    fullPlayerDragRef.current = null;
                    return;
                  }
                  if (rawDy >= 6 && rawDy > Math.abs(rawDx) * 1.1) {
                    drag.verticalLocked = true;
                    stopFullPlayerAnim();
                    setIsFullPlayerDragging(true);
                    try {
                      e.currentTarget.setPointerCapture(e.pointerId);
                    } catch {
                      // Ignore
                    }
                  } else {
                    return;
                  }
                }
                const now = performance.now();
                const dt = Math.max(4, now - drag.lastTime);
                const instVy = ((e.clientY - drag.lastY) / dt) * 1000;
                drag.vy = drag.vy * 0.45 + instVy * 0.55;
                drag.lastY = e.clientY;
                drag.lastTime = now;

                const dy = Math.max(0, rawDy);
                const dismissSpan = Math.max(220, frameH * 0.56);
                const nextProgress = Math.max(0.02, Math.min(1, 1 - dy / dismissSpan));
                fullPlayerProgressRef.current = nextProgress;
                applyFullPlayerDom(nextProgress);
              }}
              onPointerUp={(e) => {
                const drag = fullPlayerDragRef.current;
                fullPlayerDragRef.current = null;
                setIsFullPlayerDragging(false);
                if (e.currentTarget.hasPointerCapture(e.pointerId)) {
                  try {
                    e.currentTarget.releasePointerCapture(e.pointerId);
                  } catch {
                    // Ignore
                  }
                }
                if (!drag || drag.pointerId !== e.pointerId || !drag.verticalLocked) return;
                const curr = fullPlayerProgressRef.current;
                if (drag.vy >= 420 || curr < 0.56) {
                  closeFullPlayerToOrigin(curr);
                } else {
                  animateFullPlayerTo(1, 210);
                }
              }}
              onPointerCancel={(e) => {
                fullPlayerDragRef.current = null;
                setIsFullPlayerDragging(false);
                if (e.currentTarget.hasPointerCapture(e.pointerId)) {
                  try {
                    e.currentTarget.releasePointerCapture(e.pointerId);
                  } catch {
                    // Ignore
                  }
                }
                animateFullPlayerTo(1, 210);
              }}
              data-testid="full-player-modal"
              data-dragging={isFullPlayerDragging ? 'true' : 'false'}
            >
              {/* Low-Power Liquid Ink-in-Water Mixing (static base + 2 paused-aware plumes) */}
              <div
                aria-hidden="true"
                className={`pointer-events-none absolute inset-0 z-0 overflow-hidden transition-opacity duration-500 ${
                  isPlaying ? 'opacity-100' : 'opacity-70'
                }`}
              >
                <div
                  className="absolute inset-0"
                  style={{
                    background: isDark
                      ? 'linear-gradient(155deg, rgba(124,58,237,0.24) 0%, rgba(7,5,11,0) 48%, rgba(99,102,241,0.18) 100%)'
                      : 'linear-gradient(155deg, rgba(243,232,255,0.70) 0%, rgba(255,255,255,0) 50%, rgba(237,233,254,0.56) 100%)',
                  }}
                />
                <div
                  className="viorik-ink-plume-1 absolute -left-1/3 top-[10%] w-[180%] h-[48%]"
                  style={{
                    animationPlayState: isPlaying ? 'running' : 'paused',
                    background: isDark
                      ? 'radial-gradient(ellipse 92% 46% at 50% 50%, rgba(168,85,247,0.58) 0%, rgba(124,58,237,0.34) 34%, rgba(109,40,217,0.10) 68%, rgba(7,5,11,0) 100%)'
                      : 'radial-gradient(ellipse 92% 46% at 50% 50%, rgba(168,85,247,0.32) 0%, rgba(192,132,252,0.20) 36%, rgba(233,213,255,0.08) 68%, rgba(255,255,255,0) 100%)',
                  }}
                />
                <div
                  className="viorik-ink-plume-2 absolute -right-1/3 top-[42%] w-[175%] h-[46%]"
                  style={{
                    animationPlayState: isPlaying ? 'running' : 'paused',
                    background: isDark
                      ? 'radial-gradient(ellipse 92% 44% at 50% 50%, rgba(192,132,252,0.42) 0%, rgba(99,102,241,0.28) 34%, rgba(124,58,237,0.08) 68%, rgba(7,5,11,0) 100%)'
                      : 'radial-gradient(ellipse 92% 44% at 50% 50%, rgba(124,58,237,0.24) 0%, rgba(216,180,254,0.18) 36%, rgba(243,232,255,0.08) 68%, rgba(255,255,255,0) 100%)',
                  }}
                />
              </div>

              <div className="relative z-10 flex items-center justify-between">
                <button
                  type="button"
                  onClick={() => closeFullPlayerToOrigin()}
                  className={`w-10 h-10 rounded-full flex items-center justify-center ${th.textPrimary} ${th.fullPlayerIconHover}`}
                  aria-label="Close full player"
                >
                  <ChevronDown className="w-6 h-6" />
                </button>
            <button
              type="button"
              onClick={onToggleLike}
              className={`w-10 h-10 rounded-full flex items-center justify-center ${th.fullPlayerIconHover}`}
              aria-label="Toggle favorite"
            >
              <Heart
                className={`w-5 h-5 ${
                  isLiked ? 'text-purple-500 fill-purple-500' : th.textMuted
                }`}
              />
            </button>
          </div>

          <div className="relative z-10 my-auto flex flex-col items-center">
            <div
              onPointerDown={(e) => {
                const now = performance.now();
                coverSwipeRef.current = {
                  active: true,
                  pointerId: e.pointerId,
                  startX: e.clientX,
                  lastX: e.clientX,
                  lastTime: now,
                  vx: 0,
                };
                try {
                  e.currentTarget.setPointerCapture(e.pointerId);
                } catch {
                  // Ignore
                }
              }}
              onPointerMove={(e) => {
                const sw = coverSwipeRef.current;
                if (!sw || !sw.active || sw.pointerId !== e.pointerId) return;
                const dx = e.clientX - sw.startX;
                const now = performance.now();
                const dt = Math.max(4, now - sw.lastTime);
                const instVx = ((e.clientX - sw.lastX) / dt) * 1000;
                sw.vx = sw.vx * 0.45 + instVx * 0.55;
                sw.lastX = e.clientX;
                sw.lastTime = now;
                setCoverSwipeOffsetX(Math.max(-130, Math.min(130, dx)));
              }}
              onPointerUp={(e) => {
                const sw = coverSwipeRef.current;
                coverSwipeRef.current = null;
                if (e.currentTarget.hasPointerCapture(e.pointerId)) {
                  try {
                    e.currentTarget.releasePointerCapture(e.pointerId);
                  } catch {
                    // Ignore
                  }
                }
                setCoverSwipeOffsetX(0);
                if (!sw || sw.pointerId !== e.pointerId) return;
                const dx = e.clientX - sw.startX;
                if (dx < -22 || (sw.vx < -140 && dx < -8)) onNext();
                else if (dx > 22 || (sw.vx > 140 && dx > 8)) onPrevious();
              }}
              onPointerCancel={(e) => {
                coverSwipeRef.current = null;
                if (e.currentTarget.hasPointerCapture(e.pointerId)) {
                  try {
                    e.currentTarget.releasePointerCapture(e.pointerId);
                  } catch {
                    // Ignore
                  }
                }
                setCoverSwipeOffsetX(0);
              }}
              style={{
                transform: coverSwipeOffsetX !== 0 ? `translate3d(${coverSwipeOffsetX}px, 0, 0)` : undefined,
                transition: coverSwipeOffsetX === 0 ? 'transform 180ms cubic-bezier(0.22, 1, 0.36, 1)' : 'none',
              }}
              className={`w-44 h-44 sm:w-52 sm:h-52 rounded-full border-2 flex items-center justify-center touch-pan-y select-none ${th.fullPlayerCircle} ${
                isPlaying
                  ? 'border-purple-500 shadow-[0_0_24px_rgba(168,85,247,0.25)]'
                  : 'border-purple-500/30'
              }`}
            >
              <Music
                className={`w-16 h-16 sm:w-20 sm:h-20 ${isPlaying ? th.accent : th.textMuted}`}
              />
            </div>

            <h3 className={`mt-5 sm:mt-8 text-base sm:text-lg font-extrabold text-center truncate max-w-full ${th.textPrimary}`}>
              {currentTrack.title}
            </h3>
          </div>

          <div className="relative z-10" dir="ltr">
            <input
              type="range"
              dir="ltr"
              min={0}
              max={safeDuration}
              value={clampedTime}
              onChange={(e) => onSeek(Number(e.target.value))}
              style={{
                background: getTrackProgressSliderGradient(clampedTime, safeDuration, isDark),
              }}
              className="mf-slider w-full"
              aria-label="Track progress"
            />
            <div className={`flex items-center justify-between text-[11px] font-mono mt-1.5 mb-5 ${th.textMuted}`}>
              <span>{formatDuration(clampedTime)}</span>
              <span>-{formatDuration(safeDuration - clampedTime)}</span>
            </div>

            <div className="flex items-center justify-between px-2 pb-2">
              <button
                type="button"
                onClick={onToggleShuffle}
                className={`w-10 h-10 rounded-full flex items-center justify-center ${
                  isShuffle ? th.accent : th.textMuted
                }`}
                aria-label="Shuffle"
              >
                <Shuffle className="w-5 h-5" />
              </button>
              <button
                type="button"
                onClick={onPrevious}
                className={`w-11 h-11 rounded-full flex items-center justify-center ${th.textPrimary} ${th.fullPlayerIconHover}`}
                aria-label="Previous"
              >
                <SkipBack className="w-7 h-7" />
              </button>
              <button
                type="button"
                onClick={onPlayPause}
                className="w-16 h-16 rounded-full bg-gradient-to-br from-purple-500 to-violet-700 flex items-center justify-center text-white shadow-lg"
                aria-label={isPlaying ? 'Pause' : 'Play'}
              >
                {isPlaying ? <Pause className="w-7 h-7" /> : <Play className="w-7 h-7" />}
              </button>
              <button
                type="button"
                onClick={onNext}
                className={`w-11 h-11 rounded-full flex items-center justify-center ${th.textPrimary} ${th.fullPlayerIconHover}`}
                aria-label="Next"
              >
                <SkipForward className="w-7 h-7" />
              </button>
              <button
                type="button"
                onClick={onToggleRepeat}
                className={`w-10 h-10 rounded-full flex items-center justify-center ${
                  repeatMode !== 'off' ? th.accent : th.textMuted
                }`}
                aria-label="Repeat"
              >
                {repeatMode === 'one' ? (
                  <Repeat1 className="w-5 h-5" />
                ) : (
                  <Repeat className="w-5 h-5" />
                )}
              </button>
            </div>
          </div>
        </div>
            <svg
              ref={fullPlayerRimSvgRef}
              width={frameW}
              height={frameH}
              viewBox={`0 0 ${frameW} ${frameH}`}
              className="pointer-events-none absolute inset-0 z-[51]"
              style={{ opacity: 0 }}
              aria-hidden="true"
            >
              <circle
                ref={fullPlayerRimGlowRef}
                cx={ox}
                cy={oy}
                r={20}
                fill="none"
                stroke="#7c3aed"
                strokeOpacity="0"
                strokeWidth="10"
              />
              <circle
                ref={fullPlayerRimCoreRef}
                cx={ox}
                cy={oy}
                r={20}
                fill="none"
                stroke="#a855f7"
                strokeOpacity="0"
                strokeWidth="2.6"
              />
              <circle
                ref={fullPlayerRimWaveRef}
                cx={ox}
                cy={oy}
                r={30}
                fill="none"
                stroke="#a855f7"
                strokeOpacity="0"
                strokeWidth="1.5"
              />
            </svg>
          </>
        );
      })()}

      {/* Branded Viorik Liquid Sonic Ripple Splash Screen Overlay */}
      {splashPhase !== 'hidden' && (
        <div
          key={splashPhase === 'visible' ? 'splash-active' : 'splash-fade'}
          data-testid="phone-splash-screen"
          onClick={() => {
            for (const id of splashTimersRef.current) {
              window.clearTimeout(id);
            }
            setSplashPhase('fading');
            const id = window.setTimeout(() => setSplashPhase('hidden'), 260);
            splashTimersRef.current = [id];
          }}
          className={`absolute inset-0 z-50 flex flex-col items-center justify-center bg-[#07050B] transition-all duration-300 ease-out cursor-pointer ${
            splashPhase === 'fading' ? 'opacity-0 scale-[1.04] pointer-events-none' : 'opacity-100 scale-100'
          }`}
          style={{
            backgroundImage:
              'radial-gradient(circle at 50% 45%, rgba(124, 58, 237, 0.28) 0%, rgba(12, 7, 22, 0.96) 46%, rgba(7, 5, 11, 1) 74%)',
          }}
        >
          <div className="relative flex items-center justify-center w-48 h-48">
            <div
              className="absolute w-28 h-28 rounded-full border border-purple-400/45 viorik-ripple"
              style={{ animationDelay: '0ms' }}
            />
            <div
              className="absolute w-28 h-28 rounded-full border border-purple-500/35 viorik-ripple"
              style={{ animationDelay: '360ms' }}
            />
            <div
              className="absolute w-28 h-28 rounded-full border border-indigo-400/25 viorik-ripple"
              style={{ animationDelay: '720ms' }}
            />
            <div className="relative w-28 h-28 rounded-[30px] border border-purple-400/55 overflow-hidden shadow-[0_14px_44px_rgba(168,85,247,0.48)] viorik-drop-in">
              <img
                src={viorikLogoUrl}
                alt="Viorik Splash Logo"
                referrerPolicy="no-referrer"
                className="w-full h-full object-cover"
              />
              <div className="pointer-events-none absolute inset-y-0 w-10 bg-gradient-to-r from-transparent via-white/25 to-transparent viorik-sheen" />
            </div>
          </div>
          <p className="mt-2 text-2xl font-extrabold tracking-[0.16em] bg-gradient-to-r from-white via-purple-200 to-white bg-clip-text text-transparent">
            Viorik
          </p>
          <div className="mt-3.5 flex items-center gap-1.5 h-5" aria-hidden="true">
            {[0, 1, 2, 3, 4].map((bar) => (
              <span
                key={bar}
                className="w-[3px] h-4 rounded-full bg-gradient-to-b from-purple-200 to-purple-500 viorik-wave-bar"
                style={{ animationDelay: `${bar * 120}ms` }}
              />
            ))}
          </div>
        </div>
      )}
    </div>
  );
};
