/**
 * @license
 * SPDX-License-Identifier: Apache-2.0
 */

import { useEffect, useRef, useState } from 'react';
import { PhonePreview } from './components/PhonePreview';
import { FlutterCodePanel } from './components/FlutterCodePanel';
import { INITIAL_PLAYLISTS, INITIAL_TRACKS } from './data/previewTracks';
import {
  AudioQuality,
  DEFAULT_EQ_BANDS,
  EQ_PROFILE_PRESETS,
  EqProfileId,
  EqualizerPreset,
  LanguagePreference,
  PreviewPlaylist,
  PreviewTrack,
  RepeatMode,
  ThemePreference,
  getEqProfileBands,
  getNextTrackIndex,
  getNextTrackOnAutoComplete,
  getPlaylistTracks,
  getPreviousTrackIndex,
  resolveIsArabicLanguage,
  resolveIsDarkTheme,
  resolvePlaylistStartTrack,
} from './utils/playerLogic';
import { webAudioPreviewEngine } from './utils/webAudioPreviewEngine';

export default function App() {
  const [tracks, setTracks] = useState<PreviewTrack[]>(INITIAL_TRACKS);
  const [playlists, setPlaylists] = useState<PreviewPlaylist[]>(INITIAL_PLAYLISTS);
  const [currentTrack, setCurrentTrack] = useState<PreviewTrack | null>(INITIAL_TRACKS[0] ?? null);
  const [isPlaying, setIsPlaying] = useState(false);
  const [currentTime, setCurrentTime] = useState(0);
  const [duration, setDuration] = useState(INITIAL_TRACKS[0]?.duration ?? 180);
  const [isShuffle, setIsShuffle] = useState(false);
  const [repeatMode, setRepeatMode] = useState<RepeatMode>('off');
  const [likedIds, setLikedIds] = useState<Set<string>>(() => new Set(['track-1']));
  const [isVip, setIsVip] = useState(false);

  const [themePreference, setThemePreference] = useState<ThemePreference>('system');
  const [languagePreference, setLanguagePreference] = useState<LanguagePreference>('system');
  const [systemPrefersDark, setSystemPrefersDark] = useState<boolean>(() =>
    typeof window !== 'undefined' && window.matchMedia
      ? window.matchMedia('(prefers-color-scheme: dark)').matches
      : true
  );

  const [audioQuality, setAudioQuality] = useState<AudioQuality>('440Hz');
  const [equalizerPreset, setEqualizerPreset] = useState<EqualizerPreset>('normal');
  const [eqProfile, setEqProfile] = useState<EqProfileId>('normal');
  const [eqBands, setEqBands] = useState<number[]>([...DEFAULT_EQ_BANDS]);
  const [speedRate, setSpeedRate] = useState(1.0);
  const [reverbMultiplier, setReverbMultiplier] = useState(1.0);
  const [sleepTimerMin, setSleepTimerMin] = useState<number | null>(null);
  const [isScreenLocked, setIsScreenLocked] = useState(false);
  const [activePlaylistId, setActivePlaylistId] = useState<string | null>(null);
  const [isMasteringBypass, setIsMasteringBypass] = useState(false);

  const playlistResumeRef = useRef<Map<string, { trackId: string; positionSeconds: number }>>(new Map());
  const objectUrlsRef = useRef<string[]>([]);

  useEffect(() => {
    if (typeof window === 'undefined' || !window.matchMedia) return;
    const mq = window.matchMedia('(prefers-color-scheme: dark)');
    const onChange = (e: MediaQueryListEvent) => setSystemPrefersDark(e.matches);
    mq.addEventListener('change', onChange);
    return () => mq.removeEventListener('change', onChange);
  }, []);

  useEffect(() => {
    return () => {
      for (const u of objectUrlsRef.current) {
        URL.revokeObjectURL(u);
      }
    };
  }, []);

  const isDark = resolveIsDarkTheme(themePreference, systemPrefersDark);
  const systemLocale = typeof navigator !== 'undefined' ? navigator.language || 'en' : 'en';
  const isArabic = resolveIsArabicLanguage(languagePreference, systemLocale);

  const getActiveQueue = (playlistId: string | null = activePlaylistId): PreviewTrack[] => {
    if (playlistId) {
      const pl = playlists.find((p) => p.id === playlistId);
      if (pl) {
        const plTracks = getPlaylistTracks(tracks, pl);
        if (plTracks.length > 0) return plTracks;
      }
    }
    return tracks;
  };

  const playTrack = (track: PreviewTrack, startAt = 0, playlistId: string | null = activePlaylistId) => {
    setCurrentTrack(track);
    setDuration(track.duration);
    setCurrentTime(startAt);
    setIsPlaying(true);
    webAudioPreviewEngine.playTrack(track.duration, startAt, track.localFileUrl);
    if (playlistId) {
      playlistResumeRef.current.set(playlistId, { trackId: track.id, positionSeconds: startAt });
    }
  };

  useEffect(() => {
    webAudioPreviewEngine.setCallbacks(
      (sec) => {
        setCurrentTime(sec);
        if (activePlaylistId && currentTrack) {
          playlistResumeRef.current.set(activePlaylistId, {
            trackId: currentTrack.id,
            positionSeconds: sec,
          });
        }
      },
      () => {
        if (!currentTrack) {
          setIsPlaying(false);
          return;
        }
        const queue = getActiveQueue(activePlaylistId);
        const result = getNextTrackOnAutoComplete(
          queue,
          currentTrack.id,
          isShuffle,
          repeatMode,
          activePlaylistId !== null
        );
        if (result.completedPlaylist || !result.nextTrack) {
          setIsPlaying(false);
          setCurrentTime(0);
          if (activePlaylistId) {
            playlistResumeRef.current.delete(activePlaylistId);
          }
          return;
        }
        playTrack(result.nextTrack, 0, activePlaylistId);
      },
      (dur) => {
        if (dur > 0) {
          setDuration(dur);
        }
      }
    );
  });

  useEffect(() => {
    if (sleepTimerMin === null || !isPlaying) return;
    const id = window.setTimeout(() => {
      webAudioPreviewEngine.pause();
      setIsPlaying(false);
      setSleepTimerMin(null);
    }, sleepTimerMin * 60 * 1000);
    return () => window.clearTimeout(id);
  }, [sleepTimerMin, isPlaying]);

  const handleSelectTrack = (track: PreviewTrack) => {
    setActivePlaylistId(null);
    playTrack(track, 0, null);
  };

  const handleSelectTrackFromPlaylist = (track: PreviewTrack, playlistId: string) => {
    setActivePlaylistId(playlistId);
    playTrack(track, 0, playlistId);
  };

  const handlePlayPause = () => {
    if (isPlaying) {
      webAudioPreviewEngine.pause();
      setIsPlaying(false);
    } else if (currentTrack) {
      setIsPlaying(true);
      webAudioPreviewEngine.playTrack(currentTrack.duration, currentTime, currentTrack.localFileUrl);
    }
  };

  const handleStop = () => {
    webAudioPreviewEngine.pause();
    setIsPlaying(false);
    setCurrentTime(0);
  };

  const handleNext = () => {
    const queue = getActiveQueue();
    if (!currentTrack || queue.length === 0) return;
    const idx = queue.findIndex((t) => t.id === currentTrack.id);
    const nextIdx = getNextTrackIndex(idx, queue.length, isShuffle);
    playTrack(queue[nextIdx], 0, activePlaylistId);
  };

  const handlePrevious = () => {
    const queue = getActiveQueue();
    if (!currentTrack || queue.length === 0) return;
    const idx = queue.findIndex((t) => t.id === currentTrack.id);
    const prevIdx = getPreviousTrackIndex(idx, queue.length);
    playTrack(queue[prevIdx], 0, activePlaylistId);
  };

  const handleSeek = (sec: number) => {
    setCurrentTime(sec);
    webAudioPreviewEngine.seek(sec);
  };

  const handleToggleShuffle = () => setIsShuffle((v) => !v);

  const handleToggleRepeat = () => {
    setRepeatMode((m) => (m === 'off' ? 'all' : m === 'all' ? 'one' : 'off'));
  };

  const handleToggleLike = () => {
    if (!currentTrack) return;
    setLikedIds((prev) => {
      const next = new Set(prev);
      if (next.has(currentTrack.id)) {
        next.delete(currentTrack.id);
      } else {
        next.add(currentTrack.id);
      }
      return next;
    });
  };

  const handleCreatePlaylist = (title: string) => {
    const created: PreviewPlaylist = {
      id: `pl-${Date.now()}`,
      title,
      curator: 'Viorik',
      trackCountLabel: currentTrack ? '1' : '0',
      trackIds: currentTrack ? [currentTrack.id] : [],
    };
    setPlaylists((prev) => [created, ...prev]);
  };

  const handleTogglePlaylistPlayPause = (playlist: PreviewPlaylist) => {
    const plTracks = getPlaylistTracks(tracks, playlist);
    const isThisActive =
      activePlaylistId === playlist.id &&
      currentTrack !== null &&
      plTracks.some((t) => t.id === currentTrack.id);

    if (isThisActive) {
      handlePlayPause();
      return;
    }
    if (plTracks.length === 0) return;

    const { track, positionSeconds } = resolvePlaylistStartTrack(
      plTracks,
      playlistResumeRef.current.get(playlist.id),
      isVip
    );
    if (!track) return;
    setActivePlaylistId(playlist.id);
    playTrack(track, positionSeconds, playlist.id);
  };

  const handleToggleTrackInPlaylist = (playlistId: string, trackId: string) => {
    setPlaylists((prev) =>
      prev.map((pl) => {
        if (pl.id !== playlistId) return pl;
        const exists = pl.trackIds.includes(trackId);
        const trackIds = exists
          ? pl.trackIds.filter((id) => id !== trackId)
          : [...pl.trackIds, trackId];
        return { ...pl, trackIds, trackCountLabel: String(trackIds.length) };
      })
    );
  };

  const handleChangeQuality = (q: AudioQuality) => {
    setAudioQuality(q);
    webAudioPreviewEngine.setSpeedAndQuality(speedRate, q);
  };

  const handleChangeEqualizer = (eq: EqualizerPreset) => {
    setEqualizerPreset(eq);
    webAudioPreviewEngine.setEqualizerAndReverb(eq, reverbMultiplier);
  };

  const handleSelectEqProfile = (profile: EqProfileId) => {
    setEqProfile(profile);
    const nextBands =
      profile === 'custom' ? eqBands : [...EQ_PROFILE_PRESETS[profile]];
    setEqBands(nextBands);
    webAudioPreviewEngine.setEqualizerBands(nextBands);
  };

  const handleChangeEqBand = (index: number, value: number) => {
    setEqProfile('custom');
    const next = getEqProfileBands('custom', eqBands.map((b, i) => (i === index ? value : b)));
    setEqBands(next);
    webAudioPreviewEngine.setEqualizerBands(next);
  };

  const handleResetEqBands = () => {
    setEqProfile('normal');
    const next = [...DEFAULT_EQ_BANDS];
    setEqBands(next);
    webAudioPreviewEngine.setEqualizerBands(next);
  };

  const handleChangeSpeed = (speed: number) => {
    setSpeedRate(speed);
    webAudioPreviewEngine.setSpeedAndQuality(speed, audioQuality);
  };

  const handleChangeReverb = (rev: number) => {
    setReverbMultiplier(rev);
    webAudioPreviewEngine.setEqualizerAndReverb(equalizerPreset, rev);
  };

  const handleToggleMasteringBypass = () => {
    setIsMasteringBypass((prev) => {
      const next = !prev;
      webAudioPreviewEngine.setMasteringBypass(next);
      return next;
    });
  };

  const handleImportAudioFiles = (fileList: FileList) => {
    const imported: PreviewTrack[] = [];
    Array.from(fileList).forEach((file, idx) => {
      const url = URL.createObjectURL(file);
      objectUrlsRef.current.push(url);
      imported.push({
        id: `local-${Date.now()}-${idx}`,
        title: file.name.replace(/\.[^/.]+$/, ''),
        artist: 'Local Device',
        album: 'Imported',
        duration: 180,
        genre: 'Audio',
        isVipExclusive: false,
        isLocal: true,
        localFileUrl: url,
      });
    });
    if (imported.length === 0) return;
    setTracks((prev) => [...imported, ...prev]);
    setActivePlaylistId(null);
    playTrack(imported[0], 0, null);
  };

  return (
    <div
      className={`min-h-dvh w-full transition-colors ${
        isDark ? 'bg-[#050308] text-white' : 'bg-[#f4effb] text-[#110b1f]'
      }`}
    >
      <main className="mx-auto max-w-7xl px-4 py-5 lg:py-8 grid grid-cols-1 xl:grid-cols-12 gap-8 items-start">
        <div className="xl:col-span-5 flex justify-center">
          <PhonePreview
            tracks={tracks}
            playlists={playlists}
            currentTrack={currentTrack}
            isPlaying={isPlaying}
            currentTime={currentTime}
            duration={duration}
            isShuffle={isShuffle}
            repeatMode={repeatMode}
            isLiked={currentTrack ? likedIds.has(currentTrack.id) : false}
            isVip={isVip}
            isDark={isDark}
            isArabic={isArabic}
            themePreference={themePreference}
            languagePreference={languagePreference}
            audioQuality={audioQuality}
            equalizerPreset={equalizerPreset}
            eqProfile={eqProfile}
            eqBands={eqBands}
            speedRate={speedRate}
            reverbMultiplier={reverbMultiplier}
            sleepTimerMin={sleepTimerMin}
            isScreenLocked={isScreenLocked}
            activePlaylistId={activePlaylistId}
            onToggleScreenLock={() => setIsScreenLocked((v) => !v)}
            onChangeThemePreference={setThemePreference}
            onChangeLanguagePreference={setLanguagePreference}
            onSelectTrack={handleSelectTrack}
            onSelectTrackFromPlaylist={handleSelectTrackFromPlaylist}
            onPlayPause={handlePlayPause}
            onStop={handleStop}
            onNext={handleNext}
            onPrevious={handlePrevious}
            onSeek={handleSeek}
            onToggleShuffle={handleToggleShuffle}
            onToggleRepeat={handleToggleRepeat}
            onToggleLike={handleToggleLike}
            onSubscribeVip={() => setIsVip(true)}
            onCancelVip={() => setIsVip(false)}
            onCreatePlaylist={handleCreatePlaylist}
            onTogglePlaylistPlayPause={handleTogglePlaylistPlayPause}
            onToggleTrackInPlaylist={handleToggleTrackInPlaylist}
            onChangeQuality={handleChangeQuality}
            onChangeEqualizer={handleChangeEqualizer}
            onSelectEqProfile={handleSelectEqProfile}
            onChangeEqBand={handleChangeEqBand}
            onResetEqBands={handleResetEqBands}
            onChangeSpeed={handleChangeSpeed}
            onChangeReverb={handleChangeReverb}
            onChangeSleepTimer={setSleepTimerMin}
            isMasteringBypass={isMasteringBypass}
            onToggleMasteringBypass={handleToggleMasteringBypass}
            onImportAudioFiles={handleImportAudioFiles}
          />
        </div>

        <div className="xl:col-span-7 hidden xl:block">
          <FlutterCodePanel
            currentTrack={currentTrack}
            isPlaying={isPlaying}
            currentTime={currentTime}
            duration={duration}
            speedRate={speedRate}
            reverbMultiplier={reverbMultiplier}
            equalizerPreset={equalizerPreset}
            audioQuality={audioQuality}
            isScreenLocked={isScreenLocked}
            isArabic={isArabic}
            onPlayPause={handlePlayPause}
            onStop={handleStop}
            onNext={handleNext}
            onPrevious={handlePrevious}
            onToggleScreenLock={() => setIsScreenLocked((v) => !v)}
          />
        </div>
      </main>
    </div>
  );
}
