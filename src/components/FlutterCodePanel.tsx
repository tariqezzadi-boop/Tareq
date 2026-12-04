import React, { useMemo, useState } from 'react';
import viorikLogoUrl from '../assets/images/viorik_droplet_logo.png';
import {
  Check,
  Code2,
  Copy,
  FileCode,
  FolderOpen,
  Lock,
  Pause,
  Play,
  SkipBack,
  SkipForward,
  Square,
  Unlock,
} from 'lucide-react';
import {
  AudioQuality,
  EqualizerPreset,
  PreviewTrack,
  formatAudioFrequency,
  formatDuration,
  formatMultiplier,
} from '../utils/playerLogic';

const rawFlutterModules = import.meta.glob(
  '/flutter_app/**/*.{dart,kt,xml,plist,yaml,gradle,kts,json,storyboard,cpp,hpp,h,mm,podspec,txt}',
  {
    query: '?raw',
    import: 'default',
    eager: true,
  }
) as Record<string, string>;

interface FlutterFileEntry {
  path: string;
  label: string;
  group:
    | 'Flutter Audio & Config'
    | 'JUCE 8 C++ DSP'
    | 'Android Native'
    | 'iOS Config'
    | 'Flutter UI & Domain';
  content: string;
}

interface FlutterCodePanelProps {
  currentTrack: PreviewTrack | null;
  isPlaying: boolean;
  currentTime: number;
  duration: number;
  speedRate: number;
  reverbMultiplier: number;
  equalizerPreset: EqualizerPreset;
  audioQuality: AudioQuality;
  isScreenLocked: boolean;
  isArabic: boolean;
  onPlayPause: () => void;
  onStop: () => void;
  onNext: () => void;
  onPrevious: () => void;
  onToggleScreenLock: () => void;
}

export const FlutterCodePanel: React.FC<FlutterCodePanelProps> = ({
  currentTrack,
  isPlaying,
  currentTime,
  duration,
  speedRate,
  reverbMultiplier,
  equalizerPreset,
  audioQuality,
  isScreenLocked,
  isArabic,
  onPlayPause,
  onStop,
  onNext,
  onPrevious,
  onToggleScreenLock,
}) => {
  const files = useMemo<FlutterFileEntry[]>(() => {
    return Object.entries(rawFlutterModules)
      .map(([fullPath, content]) => {
        const cleanPath = fullPath.replace(/^\/flutter_app\//, '');
        const label = cleanPath.split('/').pop() ?? cleanPath;
        let group: FlutterFileEntry['group'] = 'Flutter UI & Domain';
        if (cleanPath.startsWith('packages/viorik_juce_dsp/')) {
          group = 'JUCE 8 C++ DSP';
        } else if (cleanPath.startsWith('android/')) {
          group = 'Android Native';
        } else if (cleanPath.startsWith('ios/')) {
          group = 'iOS Config';
        } else if (
          cleanPath === 'pubspec.yaml' ||
          cleanPath.includes('native_audio_bridge') ||
          cleanPath.includes('notification_artwork') ||
          cleanPath.endsWith('main.dart')
        ) {
          group = 'Flutter Audio & Config';
        }
        return { path: cleanPath, label, group, content };
      })
      .sort((a, b) => a.path.localeCompare(b.path));
  }, []);

  const [selectedPath, setSelectedPath] = useState<string>(() => {
    const preferred = 'lib/core/audio/native_audio_bridge.dart';
    return files.find((f) => f.path === preferred)?.path ?? files[0]?.path ?? '';
  });

  const [copied, setCopied] = useState(false);

  const selectedFile = files.find((f) => f.path === selectedPath) ?? files[0];
  const safeDuration = duration > 0 ? duration : 1;
  const progressPct = Math.min(100, (Math.min(currentTime, safeDuration) / safeDuration) * 100);

  const handleCopy = async () => {
    if (!selectedFile) return;
    try {
      await navigator.clipboard.writeText(selectedFile.content);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1800);
    } catch {
      // Clipboard fallback ignored if blocked in headless sandbox
    }
  };

  const groups: FlutterFileEntry['group'][] = [
    'JUCE 8 C++ DSP',
    'Flutter Audio & Config',
    'Android Native',
    'iOS Config',
    'Flutter UI & Domain',
  ];

  return (
    <div className="space-y-6" dir={isArabic ? 'rtl' : 'ltr'}>
      {/* Live Cross-Platform Media Notification & Lockscreen Service Card */}
      <section className="rounded-3xl bg-[#0c0817] border border-purple-500/20 p-5">
        <div className="flex flex-wrap items-center justify-between gap-3 mb-4">
          <div>
            <h2 className="text-base font-bold text-white">
              {isArabic
                ? 'معاينة شريط الإشعارات وقفل الشاشة (Android & iOS)'
                : 'Lockscreen & Notification Preview (Android & iOS)'}
            </h2>
            <p className="text-xs text-zinc-400 mt-0.5">
              {isArabic
                ? 'شريط التحكم الموحد عبر محرك JUCE 8 (Oboe و CoreAudio) و audio_service للأندرويد والآيفون'
                : 'Unified audio controls powered by JUCE 8 C++ (Oboe & CoreAudio) & audio_service'}
            </p>
          </div>
          <button
            type="button"
            onClick={onToggleScreenLock}
            className="px-3.5 py-2 rounded-xl bg-[#130d24] border border-purple-500/30 text-xs font-semibold text-white hover:bg-purple-600/25 transition-colors flex items-center gap-2 whitespace-nowrap shrink-0"
          >
            {isScreenLocked ? <Unlock className="w-3.5 h-3.5" /> : <Lock className="w-3.5 h-3.5" />}
            <span>
              {isScreenLocked
                ? isArabic
                  ? 'إلغاء قفل الشاشة'
                  : 'Unlock Phone'
                : isArabic
                  ? 'تجربة قفل الشاشة'
                  : 'Simulate Lockscreen'}
            </span>
          </button>
        </div>

        <div
          className="rounded-2xl bg-[#130d24] border border-purple-500/25 p-4"
          dir="ltr"
          data-testid="android-notification-card"
        >
          <div className="flex flex-wrap items-center justify-between gap-2 text-[11px] text-zinc-400 mb-3">
            <span className="font-semibold text-purple-300 flex items-center gap-1.5">
              <svg
                viewBox="0 0 24 24"
                fill="currentColor"
                aria-hidden="true"
                className="w-3.5 h-3.5 text-purple-300 shrink-0"
              >
                <path
                  fillRule="evenodd"
                  clipRule="evenodd"
                  d="M12 2.1C12 2.1 18.6 9.4 18.6 14.3C18.6 18.25 15.65 21.6 12 21.6C8.35 21.6 5.4 18.25 5.4 14.3C5.4 9.4 12 2.1 12 2.1ZM9.55 11.65C8.45 12.75 7.9 13.95 8.1 15.35C8.22 16.18 8.72 16.95 9.42 17.22C9.82 17.36 10.12 16.96 9.9 16.56C9.45 15.76 9.3 14.95 9.45 14.1C9.6 13.25 10 12.48 10.25 12.08C10.45 11.72 9.92 11.28 9.55 11.65Z"
                />
              </svg>
              <span>Viorik · JUCE 8 + AudioService</span>
            </span>
            <span className="font-mono">
              {formatAudioFrequency(audioQuality)} · {equalizerPreset} · Speed{' '}
              {formatMultiplier(speedRate)} · Reverb {formatMultiplier(reverbMultiplier)}
            </span>
          </div>

          <div className="flex items-center justify-between gap-4">
            <div className="w-12 h-12 rounded-xl overflow-hidden border border-purple-500/35 shrink-0 bg-[#07050B] shadow-md shadow-purple-500/15">
              <img
                src={viorikLogoUrl}
                alt="Viorik notification artwork"
                referrerPolicy="no-referrer"
                className="w-full h-full object-cover"
              />
            </div>
            <div className="min-w-0 flex-1">
              <p className="text-sm font-bold text-white truncate">
                {currentTrack?.title ?? 'Select a track'}
              </p>
              <div className="mt-2.5 flex items-center gap-2.5">
                <span className="text-[11px] font-mono text-zinc-400">
                  {formatDuration(currentTime)}
                </span>
                <div className="flex-1 h-1.5 rounded-full bg-white/10 overflow-hidden">
                  <div
                    className="h-full bg-purple-500 transition-all"
                    style={{ width: `${progressPct}%` }}
                  />
                </div>
                <span className="text-[11px] font-mono text-zinc-400">
                  {formatDuration(safeDuration)}
                </span>
              </div>
            </div>

            <div className="flex items-center gap-1.5 shrink-0">
              <button
                type="button"
                onClick={onPrevious}
                className="w-10 h-10 rounded-full flex items-center justify-center text-zinc-300 hover:bg-purple-500/20"
                aria-label="Media notification previous"
              >
                <SkipBack className="w-4 h-4" />
              </button>
              <button
                type="button"
                onClick={onPlayPause}
                className="w-11 h-11 rounded-full bg-purple-600 hover:bg-purple-500 flex items-center justify-center text-white transition-colors"
                aria-label={isPlaying ? 'Media notification pause' : 'Media notification play'}
              >
                {isPlaying ? <Pause className="w-4 h-4" /> : <Play className="w-4 h-4" />}
              </button>
              <button
                type="button"
                onClick={onNext}
                className="w-10 h-10 rounded-full flex items-center justify-center text-zinc-300 hover:bg-purple-500/20"
                aria-label="Media notification next"
              >
                <SkipForward className="w-4 h-4" />
              </button>
              <button
                type="button"
                onClick={onStop}
                className="w-10 h-10 rounded-full flex items-center justify-center text-zinc-300 hover:bg-purple-500/20"
                aria-label="Media notification stop"
              >
                <Square className="w-3.5 h-3.5 fill-current" />
              </button>
            </div>
          </div>
        </div>
      </section>

      {/* Flutter + Dart + Kotlin Source Code Explorer */}
      <section className="rounded-3xl bg-[#0c0817] border border-purple-500/20 overflow-hidden">
        <div className="px-5 py-4 border-b border-white/10 flex flex-wrap items-center justify-between gap-3">
          <div className="flex items-center gap-2.5">
            <Code2 className="w-5 h-5 text-purple-400" />
            <div>
              <h2 className="text-sm font-bold text-white">
                {isArabic
                  ? `ملفات المشروع الحقيقية في flutter_app (${files.length} ملف)`
                  : `Real Flutter, Android & iOS Source Files (${files.length} files)`}
              </h2>
            </div>
          </div>
          {selectedFile && (
            <button
              type="button"
              onClick={handleCopy}
              className="px-3.5 py-2 rounded-xl bg-[#130d24] border border-purple-500/30 text-xs font-semibold text-white hover:bg-purple-600/25 transition-colors flex items-center gap-1.5 whitespace-nowrap shrink-0"
            >
              {copied ? <Check className="w-3.5 h-3.5 text-purple-400" /> : <Copy className="w-3.5 h-3.5" />}
              <span>{copied ? (isArabic ? 'تم النسخ' : 'Copied') : isArabic ? 'نسخ الكود' : 'Copy Code'}</span>
            </button>
          )}
        </div>

        <div className="grid grid-cols-1 md:grid-cols-12 min-h-[430px]" dir="ltr">
          {/* File Tree Sidebar */}
          <aside className="md:col-span-5 border-b md:border-b-0 md:border-r border-white/10 p-3 max-h-[440px] overflow-y-auto space-y-4">
            {groups.map((groupName) => {
              const items = files.filter((f) => f.group === groupName);
              if (items.length === 0) return null;
              return (
                <div key={groupName}>
                  <p className="px-2 mb-1.5 text-[11px] font-semibold text-zinc-400 flex items-center gap-1.5">
                    <FolderOpen className="w-3.5 h-3.5 text-purple-400" />
                    <span>{groupName}</span>
                  </p>
                  <div className="space-y-1">
                    {items.map((file) => {
                      const active = file.path === selectedFile?.path;
                      return (
                        <button
                          key={file.path}
                          type="button"
                          onClick={() => setSelectedPath(file.path)}
                          className={`w-full flex items-center gap-2 px-2.5 py-2 rounded-xl text-left text-xs transition-colors ${
                            active
                              ? 'bg-purple-600/20 text-white border border-purple-500/40'
                              : 'text-zinc-300 hover:bg-white/5 border border-transparent'
                          }`}
                        >
                          <FileCode className="w-3.5 h-3.5 shrink-0 text-purple-400" />
                          <span className="truncate font-mono text-[11px]">{file.label}</span>
                        </button>
                      );
                    })}
                  </div>
                </div>
              );
            })}
          </aside>

          {/* Code Viewer */}
          <div className="md:col-span-7 flex flex-col bg-[#07050b]">
            {selectedFile ? (
              <>
                <div className="px-4 py-2.5 border-b border-white/10 text-[11px] font-mono text-zinc-400 truncate">
                  flutter_app/{selectedFile.path}
                </div>
                <pre className="p-4 text-[11px] leading-relaxed font-mono text-zinc-200 overflow-auto max-h-[395px]">
                  <code>{selectedFile.content}</code>
                </pre>
              </>
            ) : (
              <div className="p-6 text-xs text-zinc-400">No source files found.</div>
            )}
          </div>
        </div>
      </section>
    </div>
  );
};
