import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/audio/native_audio_bridge.dart';
import '../../core/billing/store_billing_service.dart';
import '../../core/responsive/device_adaptation.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/track_entity.dart';
import '../../domain/entities/subscription_entity.dart';
import '../../data/datasources/local_music_datasource.dart';
import '../../data/repositories/music_repository_impl.dart';
import '../widgets/bottom_dock.dart';
import '../widgets/mini_player.dart';
import '../widgets/water_droplet_route.dart';
import 'full_player_screen.dart';
import 'home_screen.dart';
import 'playlists_screen.dart';
import 'subscriptions_screen.dart';
import 'settings_screen.dart';

class _HighSensitivityPagePhysics extends PageScrollPhysics {
  final double minFlingDistanceOverride;
  final double minFlingVelocityOverride;

  const _HighSensitivityPagePhysics({
    super.parent,
    this.minFlingDistanceOverride = 2.5,
    this.minFlingVelocityOverride = 28.0,
  });

  @override
  _HighSensitivityPagePhysics applyTo(ScrollPhysics? ancestor) {
    return _HighSensitivityPagePhysics(
      parent: buildParent(ancestor),
      minFlingDistanceOverride: minFlingDistanceOverride,
      minFlingVelocityOverride: minFlingVelocityOverride,
    );
  }

  @override
  double get minFlingDistance => minFlingDistanceOverride;

  @override
  double get minFlingVelocity => minFlingVelocityOverride;

  @override
  SpringDescription get spring => const SpringDescription(
        mass: 0.38,
        stiffness: 220.0,
        damping: 26.0,
      );
}

class MainNavigationScreen extends StatefulWidget {
  final bool isArabic;
  final String themePreference;
  final String languagePreference;
  final ValueChanged<String> onThemePreferenceChanged;
  final ValueChanged<String> onLanguagePreferenceChanged;
  final VoidCallback? onInitialReady;

  const MainNavigationScreen({
    super.key,
    required this.isArabic,
    required this.themePreference,
    required this.languagePreference,
    required this.onThemePreferenceChanged,
    required this.onLanguagePreferenceChanged,
    this.onInitialReady,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  // Navigation tabs:
  // 0 = Subscriptions ($2) [Left]
  // 1 = Home               [Center-Left]
  // 2 = Playlists          [Center-Right, next to Home]
  // 3 = Settings           [Right]
  int _currentTabIndex = 1;
  bool _isSettingsInSubPage = false;
  bool _isFullPlayerRouteOpen = false;
  late final PageController _pageController;

  final GlobalKey<HomeScreenState> _homeKey = GlobalKey<HomeScreenState>();
  final GlobalKey<PlaylistsScreenState> _playlistsKey =
      GlobalKey<PlaylistsScreenState>();
  final GlobalKey<SettingsScreenState> _settingsKey =
      GlobalKey<SettingsScreenState>();

  late final LocalMusicDataSource _dataSource;
  late final MusicRepositoryImpl _musicRepository;
  late final SubscriptionRepositoryImpl _subscriptionRepository;
  StreamSubscription<AudioPlaybackState>? _audioSub;
  StreamSubscription<bool>? _permissionSub;

  List<TrackEntity> _tracks = [];
  int _deviceTracksOffset = 0;
  bool _hasMoreDeviceTracks = false;
  bool _isLoadingMoreTracks = false;
  bool _hasTriggeredResumeScan = false;
  SubscriptionEntity _subscription = const SubscriptionEntity(
    isVip: false,
    planName: 'Viorik VIP Pass',
    priceFormatted: '\$2.00',
    renewsOn: 'Dec 4, 2026',
    memberId: 'VIORIK-VIP-2026-99',
  );

  TrackEntity? _currentTrack;
  bool _hasSelectedTrack = false;
  bool _isPlaying = false;
  bool _needsSessionStartSeek = false;
  final ValueNotifier<TrackEntity?> _currentTrackNotifier = ValueNotifier<TrackEntity?>(null);
  final ValueNotifier<bool> _isPlayingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> _currentTimeNotifier = ValueNotifier<int>(0);
  final ValueNotifier<int> _durationNotifier = ValueNotifier<int>(180);
  final ValueNotifier<bool> _isShuffleNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> _repeatModeNotifier = ValueNotifier<String>('off');
  final ValueNotifier<Set<String>> _likedTrackIdsNotifier = ValueNotifier<Set<String>>({'track-1'});
  final math.Random _shuffleRandom = math.Random();
  DateTime _lastResumePersistAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastSessionPersistAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isShuffle = false;
  String _repeatMode = 'off';
  final Set<String> _likedTrackIds = {'track-1'};
  String? _activePlaylistId;
  AudioSettingsData _audioSettings = const AudioSettingsData();

  List<PlaylistModel> _playlists = [];
  Map<String, PlaylistResumeEntry> _playlistResumeMap = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageController = PageController(initialPage: _currentTabIndex);
    _dataSource = LocalMusicDataSource();
    _musicRepository = MusicRepositoryImpl(_dataSource);
    _subscriptionRepository = SubscriptionRepositoryImpl(_dataSource);
    _loadInitialData();

    _audioSub = NativeAudioBridge.instance.stateStream.listen((state) {
      if (!mounted) return;
      _currentTimeNotifier.value = state.positionSeconds;
      if (state.durationSeconds > 0) {
        _durationNotifier.value = state.durationSeconds;
      }

      if (_isPlaying != state.isPlaying) {
        _isPlayingNotifier.value = state.isPlaying;
        setState(() {
          _isPlaying = state.isPlaying;
        });
      }

      if (_activePlaylistId != null && _currentTrack != null && state.positionSeconds > 0) {
        _savePlaylistProgress(
          _activePlaylistId!,
          _currentTrack!.id,
          state.positionSeconds,
          forcePersist: !state.isPlaying,
        );
      }

      _persistPlaybackSession(force: !state.isPlaying);

      if (state.completed) {
        _handleTrackCompleted();
      }
    });
    _permissionSub = NativeAudioBridge.instance.permissionGrantedStream.listen((granted) {
      if (granted && mounted) {
        _refreshDeviceTracks();
      }
    });

    StoreBillingService.instance.onVipStatusResolved = (isVip) async {
      final updated = await _dataSource.setVip(isVip);
      if (!mounted) return;
      setState(() {
        _subscription = updated;
      });
    };

    NativeAudioBridge.instance.onSkipNext = _onNext;
    NativeAudioBridge.instance.onSkipPrevious = _onPrevious;
    NativeAudioBridge.instance.onStopped = _handleExternalStopped;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _persistPlaybackSession(force: true);
      if (_activePlaylistId != null && _currentTrack != null) {
        _savePlaylistProgress(
          _activePlaylistId!,
          _currentTrack!.id,
          _currentTimeNotifier.value,
          forcePersist: true,
        );
      }
    } else if (state == AppLifecycleState.resumed &&
        !_hasTriggeredResumeScan &&
        !_tracks.any((t) => (t.localFilePath ?? '').isNotEmpty)) {
      _checkAndRefreshAfterPermissionResume();
    }
  }

  Future<void> _checkAndRefreshAfterPermissionResume() async {
    if (await NativeAudioBridge.instance.hasAudioPermission()) {
      _hasTriggeredResumeScan = true;
      if (mounted) {
        await _refreshDeviceTracks();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _persistPlaybackSession(force: true);
    if (NativeAudioBridge.instance.onSkipNext == _onNext) {
      NativeAudioBridge.instance.onSkipNext = null;
    }
    if (NativeAudioBridge.instance.onSkipPrevious == _onPrevious) {
      NativeAudioBridge.instance.onSkipPrevious = null;
    }
    if (NativeAudioBridge.instance.onStopped == _handleExternalStopped) {
      NativeAudioBridge.instance.onStopped = null;
    }
    StoreBillingService.instance.onVipStatusResolved = null;
    _audioSub?.cancel();
    _permissionSub?.cancel();
    _pageController.dispose();
    _currentTrackNotifier.dispose();
    _isPlayingNotifier.dispose();
    _currentTimeNotifier.dispose();
    _durationNotifier.dispose();
    _isShuffleNotifier.dispose();
    _repeatModeNotifier.dispose();
    _likedTrackIdsNotifier.dispose();
    super.dispose();
  }

  void _handleExternalStopped() {
    if (!mounted) return;
    _needsSessionStartSeek = false;
    _currentTimeNotifier.value = 0;
    _isPlayingNotifier.value = false;
    setState(() {
      _isPlaying = false;
    });
    _persistPlaybackSession(force: true);
  }

  Future<void> _onImportFiles() async {
    final imported = await NativeAudioBridge.instance.importDeviceAudioFiles();
    if (imported.isEmpty || !mounted) return;
    setState(() {
      final existingPaths = _tracks.map((t) => t.localFilePath).toSet();
      final fresh = imported.where((t) => !existingPaths.contains(t.localFilePath)).toList();
      _tracks = [...fresh, ..._tracks];
    });
    await _dataSource.saveCachedTracks(_tracks);
    await _playSelectedTrack(imported.first);
  }

  List<TrackEntity> _mergeTracksPreservingLoaded({
    required List<TrackEntity> latestBatch,
    required List<TrackEntity> cached,
  }) {
    final existingIds = <String>{};
    final existingPaths = <String>{};
    final imported = <TrackEntity>[];
    final previouslyLoadedDevice = <TrackEntity>[];

    for (final t in cached) {
      final path = t.localFilePath ?? '';
      if (path.isEmpty) continue;
      if (t.album == 'Imported') {
        imported.add(t);
      } else {
        previouslyLoadedDevice.add(t);
      }
      existingIds.add(t.id);
      existingPaths.add(path);
    }

    // Add any newly discovered tracks from latest MediaStore head without dropping already-loaded batches
    final brandNew = latestBatch.where((t) {
      final path = t.localFilePath ?? '';
      return !existingIds.contains(t.id) &&
          (path.isEmpty || !existingPaths.contains(path));
    }).toList();

    return [...imported, ...brandNew, ...previouslyLoadedDevice];
  }

  void _applyTrackListAndRestoreSession(
    List<TrackEntity> tracks,
    PlaybackSessionData session, {
    bool allowFallbackTrack = true,
  }) {
    _tracks = tracks;
    if (tracks.isEmpty) return;

    TrackEntity? restoredTrack;
    if (session.trackId != null && session.trackId!.isNotEmpty) {
      restoredTrack = tracks.cast<TrackEntity?>().firstWhere(
            (t) => t?.id == session.trackId,
            orElse: () => null,
          );
    }

    if (restoredTrack != null) {
      final maxSec = restoredTrack.duration > 0 ? restoredTrack.duration - 1 : 0;
      final restoredPos = session.positionSeconds.clamp(0, maxSec);
      _currentTrack = restoredTrack;
      _hasSelectedTrack = session.hasSelectedTrack;
      _activePlaylistId = session.activePlaylistId;
      _isShuffle = session.isShuffle;
      _repeatMode = session.repeatMode;
      _needsSessionStartSeek = restoredPos > 0;
      _currentTrackNotifier.value = restoredTrack;
      _durationNotifier.value = restoredTrack.duration > 0 ? restoredTrack.duration : 180;
      _currentTimeNotifier.value = restoredPos;
      _isShuffleNotifier.value = _isShuffle;
      _repeatModeNotifier.value = _repeatMode;
    } else if (allowFallbackTrack && _currentTrack == null) {
      _currentTrack = tracks[0];
      _currentTrackNotifier.value = _currentTrack;
      _durationNotifier.value = _currentTrack!.duration;
    } else if (_currentTrack != null) {
      final refreshed = tracks.cast<TrackEntity?>().firstWhere(
            (t) => t?.id == _currentTrack!.id,
            orElse: () => null,
          );
      if (refreshed != null) {
        _currentTrack = refreshed;
        _currentTrackNotifier.value = refreshed;
      }
    }
  }

  Future<void> _loadInitialData() async {
    List<TrackEntity> cachedTracks = const [];
    bool? cachedHasMore;
    PlaybackSessionData savedSession = const PlaybackSessionData(
      trackId: null,
      positionSeconds: 0,
      hasSelectedTrack: false,
      activePlaylistId: null,
      isShuffle: false,
      repeatMode: 'off',
    );
    var isVip = false;

    try {
      // Stage 1: Load persisted preferences, cached library (all previously loaded batches), and session instantly
      cachedTracks = await _dataSource.getCachedTracks();
      cachedHasMore = await _dataSource.getCachedTracksHasMore();
      final sub = await _subscriptionRepository.getSubscription();
      isVip = sub.isVip;
      final resumeMap = await _dataSource.getPlaylistResumeMap();
      final storedPlaylists = await _dataSource.getStoredPlaylistsJson();
      final storedLikes = await _dataSource.getLikedTrackIds();
      final savedAudio = await _dataSource.getAudioSettings();
      savedSession = await _dataSource.getPlaybackSession();

      await _applySavedAudioSettings(savedAudio);

      if (!mounted) return;
      setState(() {
        _subscription = sub;
        _playlistResumeMap = resumeMap;
        _audioSettings = savedAudio;
        if (storedPlaylists != null) {
          _playlists = storedPlaylists.map(PlaylistModel.fromJson).toList();
        }
        if (storedLikes != null) {
          _likedTrackIds
            ..clear()
            ..addAll(storedLikes);
          _likedTrackIdsNotifier.value = Set<String>.from(_likedTrackIds);
        }
        if (cachedTracks.isNotEmpty) {
          _deviceTracksOffset = cachedTracks
              .where((t) => t.album != 'Imported' && (t.localFilePath ?? '').isNotEmpty)
              .length;
          _hasMoreDeviceTracks = cachedHasMore ?? false;
          _applyTrackListAndRestoreSession(
            cachedTracks,
            savedSession,
            allowFallbackTrack: true,
          );
        } else {
          _isShuffle = savedSession.isShuffle;
          _repeatMode = savedSession.repeatMode;
          _isShuffleNotifier.value = _isShuffle;
          _repeatModeNotifier.value = _repeatMode;
        }
      });
    } finally {
      // Core UI + audio settings are ready immediately at device speed
      widget.onInitialReady?.call();
    }

    // Stage 2: Initialize store billing & scan latest tracks in background without blocking entry
    unawaited(StoreBillingService.instance.init(initialVip: isVip));
    await _refreshDeviceTracks(
      savedSession: savedSession,
      cachedTracks: cachedTracks,
      cachedHasMore: cachedHasMore,
    );
  }

  Future<void> _refreshDeviceTracks({
    PlaybackSessionData? savedSession,
    List<TrackEntity>? cachedTracks,
    bool? cachedHasMore,
  }) async {
    final cached = cachedTracks ?? await _dataSource.getCachedTracks();
    final savedMore = cachedHasMore ?? await _dataSource.getCachedTracksHasMore();
    final session = savedSession ?? await _dataSource.getPlaybackSession();
    final cachedDeviceCount = cached
        .where((t) => t.album != 'Imported' && (t.localFilePath ?? '').isNotEmpty)
        .length;

    final page = await NativeAudioBridge.instance.scanDeviceAudioPage(
      limit: NativeAudioBridge.defaultFetchLimit,
      offset: 0,
    );
    final deviceTracks = page.tracks;

    final List<TrackEntity> merged;
    final bool nextHasMore;
    final int nextOffset;

    if (cachedDeviceCount > 0) {
      merged = deviceTracks.isNotEmpty
          ? _mergeTracksPreservingLoaded(latestBatch: deviceTracks, cached: cached)
          : cached;
      nextOffset = merged
          .where((t) => t.album != 'Imported' && (t.localFilePath ?? '').isNotEmpty)
          .length;
      nextHasMore = savedMore ?? (page.hasMore && nextOffset <= deviceTracks.length);
      if (merged.length > cached.length) {
        await _dataSource.saveCachedTracks(merged);
      }
    } else {
      merged = deviceTracks.isNotEmpty
          ? _mergeTracksPreservingLoaded(latestBatch: deviceTracks, cached: cached)
          : (cached.isNotEmpty ? cached : await _musicRepository.getTracks());
      nextOffset = deviceTracks.length;
      nextHasMore = page.hasMore;
      if (deviceTracks.isNotEmpty) {
        await _dataSource.saveCachedTracks(merged);
        await _dataSource.saveCachedTracksHasMore(nextHasMore);
      }
    }

    if (!mounted) return;
    setState(() {
      _deviceTracksOffset = nextOffset;
      _hasMoreDeviceTracks = nextHasMore;
      _applyTrackListAndRestoreSession(
        merged,
        session,
        allowFallbackTrack: true,
      );
    });
  }

  Future<void> _loadMoreDeviceTracks() async {
    if (_isLoadingMoreTracks || !_hasMoreDeviceTracks) return;
    setState(() => _isLoadingMoreTracks = true);
    try {
      final page = await NativeAudioBridge.instance.scanDeviceAudioPage(
        limit: NativeAudioBridge.defaultFetchLimit,
        offset: _deviceTracksOffset,
      );
      if (!mounted) return;
      final existingIds = _tracks.map((t) => t.id).toSet();
      final existingPaths = _tracks
          .map((t) => t.localFilePath ?? '')
          .where((p) => p.isNotEmpty)
          .toSet();
      final nextBatch = page.tracks
          .where((t) =>
              !existingIds.contains(t.id) &&
              ((t.localFilePath ?? '').isEmpty || !existingPaths.contains(t.localFilePath)))
          .toList();

      final updatedTracks = nextBatch.isNotEmpty ? [..._tracks, ...nextBatch] : _tracks;
      setState(() {
        _deviceTracksOffset += page.tracks.length;
        _hasMoreDeviceTracks = page.hasMore;
        _tracks = updatedTracks;
      });
      await _dataSource.saveCachedTracks(updatedTracks);
      await _dataSource.saveCachedTracksHasMore(page.hasMore);
    } finally {
      if (mounted) {
        setState(() => _isLoadingMoreTracks = false);
      }
    }
  }

  Future<void> _persistPlaybackSession({bool force = false}) async {
    final now = DateTime.now();
    if (!force && now.difference(_lastSessionPersistAt).inSeconds < 5) {
      return;
    }
    _lastSessionPersistAt = now;
    await _dataSource.savePlaybackSession(
      PlaybackSessionData(
        trackId: _currentTrack?.id,
        positionSeconds: _currentTimeNotifier.value,
        activePlaylistId: _activePlaylistId,
        isShuffle: _isShuffle,
        repeatMode: _repeatMode,
        hasSelectedTrack: _hasSelectedTrack,
      ),
    );
  }

  Future<void> _applySavedAudioSettings(AudioSettingsData s) async {
    const eqPresets = <String, List<double>>{
      'normal': [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
      'pop': [1.5, 3.0, 4.0, 2.0, -1.0, 1.0, 3.5, 4.5, 3.0],
      'classic': [4.0, 3.0, 2.0, 0.0, -1.0, 0.0, 2.5, 3.5, 4.0],
      'jazz': [3.5, 2.0, -1.0, 2.0, 3.5, 2.5, 1.0, 2.5, 3.0],
      'rock': [5.0, 4.0, 2.0, -1.5, -2.0, 1.0, 3.5, 5.0, 5.5],
    };
    final activeBands = s.eqProfile == 'custom'
        ? s.customEqBands
        : (eqPresets[s.eqProfile] ?? eqPresets['normal']!);
    await NativeAudioBridge.instance.setSpeedAndQuality(s.speedRate, s.audioQuality);
    await NativeAudioBridge.instance.setEqualizerAndReverb(s.equalizer, s.reverbMultiplier);
    await NativeAudioBridge.instance.setManualEqualizer(activeBands);
  }

  Future<void> _onAudioSettingsChanged(AudioSettingsData updated) async {
    _audioSettings = updated;
    await _dataSource.saveAudioSettings(updated);
  }

  List<TrackEntity> _resolvePlaylistTracks(PlaylistModel playlist) {
    final byId = {for (final t in _tracks) t.id: t};
    return playlist.trackIds.map((id) => byId[id]).whereType<TrackEntity>().toList();
  }

  List<TrackEntity> _getActiveQueue() {
    if (_activePlaylistId != null) {
      final pl = _playlists.cast<PlaylistModel?>().firstWhere(
            (p) => p?.id == _activePlaylistId,
            orElse: () => null,
          );
      if (pl != null) {
        final plTracks = _resolvePlaylistTracks(pl);
        if (plTracks.isNotEmpty) return plTracks;
      }
    }
    return _tracks;
  }

  Future<void> _savePlaylistProgress(
    String playlistId,
    String trackId,
    int positionSec, {
    bool forcePersist = false,
  }) async {
    final existing = _playlistResumeMap[playlistId];
    if (existing != null &&
        existing.trackId == trackId &&
        existing.positionSeconds == positionSec &&
        !forcePersist) {
      return;
    }
    _playlistResumeMap[playlistId] = PlaylistResumeEntry(
      trackId: trackId,
      positionSeconds: positionSec,
    );
    final now = DateTime.now();
    if (!forcePersist && now.difference(_lastResumePersistAt).inSeconds < 5) {
      return;
    }
    _lastResumePersistAt = now;
    await _dataSource.savePlaylistResumeMap(_playlistResumeMap);
  }

  Future<void> _clearPlaylistProgress(String playlistId) async {
    if (!_playlistResumeMap.containsKey(playlistId)) return;
    _playlistResumeMap.remove(playlistId);
    await _dataSource.savePlaylistResumeMap(_playlistResumeMap);
  }

  void _onTabTapped(int index) {
    if (_currentTabIndex != index) {
      setState(() {
        _currentTabIndex = index;
      });
    }
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _playSelectedTrack(
    TrackEntity track, {
    int startAtSeconds = 0,
    String? playlistId,
  }) async {
    final clampedStart = startAtSeconds.clamp(0, track.duration > 0 ? track.duration - 1 : 0);
    final hasPlayableSource = (track.localFilePath ?? '').isNotEmpty;

    _needsSessionStartSeek = false;
    _durationNotifier.value = track.duration;
    _currentTimeNotifier.value = clampedStart;
    _currentTrackNotifier.value = track;
    _isPlayingNotifier.value = hasPlayableSource;
    setState(() {
      _currentTrack = track;
      _hasSelectedTrack = true;
      _isPlaying = hasPlayableSource;
    });

    if (!hasPlayableSource && !kIsWeb && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            widget.isArabic
                ? 'هذا المقطع للعرض فقط — استورد ملفات MP3 أو امنح إذن الصوتيات لتشغيل أغاني هاتفك.'
                : 'Showcase track only — import audio files or grant storage permission to play device tracks.',
          ),
          action: SnackBarAction(
            label: widget.isArabic ? 'استيراد' : 'Import',
            onPressed: _onImportFiles,
          ),
        ),
      );
      return;
    }

    await NativeAudioBridge.instance.playTrack(track);
    if (clampedStart > 0) {
      await NativeAudioBridge.instance.seekTo(clampedStart);
    }
    if (playlistId != null) {
      await _savePlaylistProgress(playlistId, track.id, clampedStart, forcePersist: true);
    }
    await _persistPlaybackSession(force: true);
  }

  Future<void> _onSelectTrack(TrackEntity track, [Offset? tapOrigin]) async {
    final isSameFromHome = _currentTrack?.id == track.id && _activePlaylistId == null;
    if (isSameFromHome && _isPlaying) {
      _onOpenFullPlayer(origin: tapOrigin);
      return;
    }
    if (isSameFromHome && !_isPlaying) {
      await _onPlayPause();
      return;
    }
    setState(() {
      _activePlaylistId = null;
    });
    await _playSelectedTrack(track);
  }

  Future<void> _onSelectTrackFromPlaylist(TrackEntity track, String playlistId) async {
    setState(() {
      _activePlaylistId = playlistId;
    });
    await _playSelectedTrack(track, playlistId: playlistId);
  }

  Future<void> _onTogglePlaylistPlayPause(PlaylistModel playlist) async {
    final plTracks = _resolvePlaylistTracks(playlist);
    final isThisPlaylistActive = _activePlaylistId == playlist.id &&
        _currentTrack != null &&
        plTracks.any((t) => t.id == _currentTrack!.id);

    if (isThisPlaylistActive) {
      await _onPlayPause();
      return;
    }

    // Empty playlist does nothing and must never interrupt active Home playback
    if (plTracks.isEmpty) {
      return;
    }

    final saved = _playlistResumeMap[playlist.id];
    TrackEntity? resumeTrack;
    int resumePosition = 0;

    if (saved != null) {
      final candidate = plTracks.cast<TrackEntity?>().firstWhere(
            (t) => t?.id == saved.trackId,
            orElse: () => null,
          );
      if (candidate != null) {
        resumeTrack = candidate;
        resumePosition = saved.positionSeconds;
      }
    }

    resumeTrack ??= plTracks.first;

    setState(() {
      _activePlaylistId = playlist.id;
    });
    await _playSelectedTrack(
      resumeTrack,
      startAtSeconds: resumePosition,
      playlistId: playlist.id,
    );
  }

  void _onToggleTrackInPlaylist(String playlistId, String trackId) {
    setState(() {
      final idx = _playlists.indexWhere((p) => p.id == playlistId);
      if (idx == -1) return;
      final pl = _playlists[idx];
      final updated = List<String>.from(pl.trackIds);
      if (updated.contains(trackId)) {
        updated.remove(trackId);
      } else {
        updated.add(trackId);
      }
      _playlists[idx] = pl.copyWith(trackIds: updated);
    });
    _persistPlaylists();
  }

  void _onCreatePlaylist(String title) {
    setState(() {
      _playlists.insert(
        0,
        PlaylistModel(
          id: 'pl-${DateTime.now().millisecondsSinceEpoch}',
          title: title,
          trackIds: _currentTrack != null ? [_currentTrack!.id] : [],
        ),
      );
    });
    _persistPlaylists();
  }

  Future<void> _persistPlaylists() async {
    await _dataSource.saveStoredPlaylistsJson(
      _playlists.map((p) => p.toJson()).toList(),
    );
  }

  Future<void> _onPlayPause() async {
    if (_isPlaying) {
      await NativeAudioBridge.instance.pause();
      _isPlayingNotifier.value = false;
      setState(() => _isPlaying = false);
      if (_activePlaylistId != null && _currentTrack != null) {
        await _savePlaylistProgress(
          _activePlaylistId!,
          _currentTrack!.id,
          _currentTimeNotifier.value,
          forcePersist: true,
        );
      }
      await _persistPlaybackSession(force: true);
    } else {
      if (_currentTrack != null &&
          (_currentTrack!.localFilePath ?? '').isEmpty &&
          !kIsWeb) {
        await _playSelectedTrack(_currentTrack!);
        return;
      }
      if (_currentTrack != null && _needsSessionStartSeek) {
        await _playSelectedTrack(
          _currentTrack!,
          startAtSeconds: _currentTimeNotifier.value,
          playlistId: _activePlaylistId,
        );
        return;
      }
      if (_currentTrack != null && _currentTimeNotifier.value == 0) {
        await NativeAudioBridge.instance.playTrack(_currentTrack!);
      } else {
        await NativeAudioBridge.instance.play();
      }
      _isPlayingNotifier.value = true;
      setState(() {
        _hasSelectedTrack = true;
        _isPlaying = true;
      });
      await _persistPlaybackSession(force: true);
    }
  }

  Future<void> _handleTrackCompleted() async {
    final queue = _getActiveQueue();
    if (_currentTrack == null || queue.isEmpty) return;

    if (_repeatMode == 'one') {
      await _playSelectedTrack(_currentTrack!, playlistId: _activePlaylistId);
      return;
    }

    final currentIndex = queue.indexWhere((t) => t.id == _currentTrack!.id);
    final safeIdx = currentIndex < 0 ? 0 : currentIndex;
    if (_activePlaylistId != null &&
        !_isShuffle &&
        _repeatMode == 'off' &&
        safeIdx == queue.length - 1) {
      await NativeAudioBridge.instance.pause();
      _currentTimeNotifier.value = 0;
      _isPlayingNotifier.value = false;
      setState(() {
        _isPlaying = false;
      });
      await _clearPlaylistProgress(_activePlaylistId!);
      await _persistPlaybackSession(force: true);
      return;
    }

    final nextIndex = _isShuffle
        ? _pickShuffleIndex(queue.length, safeIdx)
        : (safeIdx + 1) % queue.length;
    await _playSelectedTrack(queue[nextIndex], playlistId: _activePlaylistId);
  }

  int _pickShuffleIndex(int length, int currentIndex) {
    if (length <= 1) return 0;
    final offset = 1 + _shuffleRandom.nextInt(length - 1);
    return (currentIndex + offset) % length;
  }

  void _onNext() {
    final queue = _getActiveQueue();
    if (_currentTrack == null || queue.isEmpty) return;
    final currentIndex = queue.indexWhere((t) => t.id == _currentTrack!.id);
    final safeIdx = currentIndex < 0 ? 0 : currentIndex;
    final nextIndex = _isShuffle
        ? _pickShuffleIndex(queue.length, safeIdx)
        : (safeIdx + 1) % queue.length;
    _playSelectedTrack(queue[nextIndex], playlistId: _activePlaylistId);
  }

  void _onPrevious() {
    final queue = _getActiveQueue();
    if (_currentTrack == null || queue.isEmpty) return;
    final currentIndex = queue.indexWhere((t) => t.id == _currentTrack!.id);
    final safeIdx = currentIndex < 0 ? 0 : currentIndex;
    final prevIndex = (safeIdx - 1 + queue.length) % queue.length;
    _playSelectedTrack(queue[prevIndex], playlistId: _activePlaylistId);
  }

  void _onOpenFullPlayer({Offset? origin}) {
    if (_currentTrack == null || _isFullPlayerRouteOpen) return;
    _isFullPlayerRouteOpen = true;
    _currentTrackNotifier.value = _currentTrack;
    _isPlayingNotifier.value = _isPlaying;
    _isShuffleNotifier.value = _isShuffle;
    _repeatModeNotifier.value = _repeatMode;
    _likedTrackIdsNotifier.value = Set<String>.from(_likedTrackIds);

    Navigator.of(context)
        .push<void>(
          WaterDropletRevealRoute<void>(
            originGlobalOffset: origin,
            builder: (_) => FullPlayerScreen(
              trackListenable: _currentTrackNotifier,
              isPlayingListenable: _isPlayingNotifier,
              currentTimeListenable: _currentTimeNotifier,
              durationListenable: _durationNotifier,
              isShuffleListenable: _isShuffleNotifier,
              repeatModeListenable: _repeatModeNotifier,
              likedTrackIdsListenable: _likedTrackIdsNotifier,
              onPlayPause: _onPlayPause,
              onNext: _onNext,
              onPrevious: _onPrevious,
              onSeek: (sec) {
                _currentTimeNotifier.value = sec;
                NativeAudioBridge.instance.seekTo(sec);
                _persistPlaybackSession(force: true);
              },
              onToggleShuffle: () {
                setState(() => _isShuffle = !_isShuffle);
                _isShuffleNotifier.value = _isShuffle;
                _persistPlaybackSession(force: true);
              },
              onToggleRepeat: () {
                setState(() {
                  _repeatMode = _repeatMode == 'off'
                      ? 'all'
                      : _repeatMode == 'all'
                          ? 'one'
                          : 'off';
                });
                _repeatModeNotifier.value = _repeatMode;
                _persistPlaybackSession(force: true);
              },
              onToggleLike: () {
                final activeTrack = _currentTrack;
                if (activeTrack == null) return;
                setState(() {
                  if (_likedTrackIds.contains(activeTrack.id)) {
                    _likedTrackIds.remove(activeTrack.id);
                  } else {
                    _likedTrackIds.add(activeTrack.id);
                  }
                });
                _likedTrackIdsNotifier.value = Set<String>.from(_likedTrackIds);
                _dataSource.saveLikedTrackIds(_likedTrackIds);
              },
            ),
          ),
        )
        .whenComplete(() {
      _isFullPlayerRouteOpen = false;
    });
  }

  Future<StoreBillingResult> _onSubscribe() {
    return StoreBillingService.instance.purchaseVip();
  }

  Future<StoreBillingResult> _onRestorePurchases() {
    return StoreBillingService.instance.restorePurchases();
  }

  @override
  Widget build(BuildContext context) {
    final mediaPadding = MediaQuery.of(context).padding;
    final adapt = DeviceAdaptation.of(context);
    final colors = AppColors.of(context);
    final isAr = widget.isArabic;
    final localTracksCount = _tracks.where((t) => t.isLocal).length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_currentTabIndex == 1 &&
            (_homeKey.currentState?.handleSystemBack() ?? false)) {
          return;
        }
        if (_currentTabIndex == 2 &&
            (_playlistsKey.currentState?.handleSystemBack() ?? false)) {
          return;
        }
        if (_currentTabIndex == 3 &&
            (_settingsKey.currentState?.handleSystemBack() ?? false)) {
          return;
        }
        if (_currentTabIndex != 1) {
          _onTabTapped(1);
          return;
        }
        SystemNavigator.pop();
      },
      child: Scaffold(
        backgroundColor: colors.background,
        body: LayoutBuilder(
          builder: (context, constraints) {
            return Stack(
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: PageView(
                    controller: _pageController,
                    dragStartBehavior: DragStartBehavior.down,
                    allowImplicitScrolling: false,
                    physics: (_currentTabIndex == 3 && _isSettingsInSubPage)
                        ? const NeverScrollableScrollPhysics()
                        : _HighSensitivityPagePhysics(
                            minFlingDistanceOverride: adapt.pagerMinFlingDistance,
                            minFlingVelocityOverride: adapt.pagerMinFlingVelocity,
                          ),
                    onPageChanged: (index) {
                      if (_currentTabIndex != index) {
                        setState(() {
                          _currentTabIndex = index;
                        });
                      }
                    },
                    children: [
                      Directionality(
                        textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                        child: SubscriptionsScreen(
                          subscription: _subscription,
                          isArabic: isAr,
                          onSubscribe: _onSubscribe,
                          onRestore: _onRestorePurchases,
                        ),
                      ),
                      Directionality(
                        textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                        child: HomeScreen(
                          key: _homeKey,
                          tracks: _tracks,
                          currentTrack: _currentTrack,
                          hasSelectedTrack: _hasSelectedTrack,
                          isPlaying: _isPlaying,
                          isVip: _subscription.isVip,
                          isArabic: isAr,
                          onSelectTrack: _onSelectTrack,
                          onOpenSubscriptions: () => _onTabTapped(0),
                          onImportFiles: _onImportFiles,
                          hasMoreTracks: _hasMoreDeviceTracks,
                          isLoadingMore: _isLoadingMoreTracks,
                          onLoadMoreTracks: _loadMoreDeviceTracks,
                        ),
                      ),
                      Directionality(
                        textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                        child: PlaylistsScreen(
                          key: _playlistsKey,
                          playlists: _playlists,
                          allTracks: _tracks,
                          currentTrack: _currentTrack,
                          isPlaying: _isPlaying,
                          isVip: _subscription.isVip,
                          isArabic: isAr,
                          activePlaylistId: _activePlaylistId,
                          onTogglePlaylistPlayPause: _onTogglePlaylistPlayPause,
                          onSelectTrackFromPlaylist: _onSelectTrackFromPlaylist,
                          onToggleTrackInPlaylist: _onToggleTrackInPlaylist,
                          onCreatePlaylist: _onCreatePlaylist,
                          onPlayPause: _onPlayPause,
                          onOpenFullPlayer: (origin) => _onOpenFullPlayer(origin: origin),
                          onOpenSubscriptions: () => _onTabTapped(0),
                        ),
                      ),
                      Directionality(
                        textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                        child: SettingsScreen(
                          key: _settingsKey,
                          isArabic: isAr,
                          themePreference: widget.themePreference,
                          languagePreference: widget.languagePreference,
                          localTracksCount: localTracksCount,
                          audioSettings: _audioSettings,
                          onAudioSettingsChanged: _onAudioSettingsChanged,
                          onThemePreferenceChanged: widget.onThemePreferenceChanged,
                          onLanguagePreferenceChanged: widget.onLanguagePreferenceChanged,
                          onSubPageChanged: (inSubPage) {
                            if (_isSettingsInSubPage != inSubPage) {
                              setState(() => _isSettingsInSubPage = inSubPage);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                Directionality(
                  textDirection: TextDirection.ltr,
                  child: BottomDock(
                    currentTabIndex: _currentTabIndex,
                    isVip: _subscription.isVip,
                    isArabic: isAr,
                    onTabTapped: _onTabTapped,
                  ),
                ),

                if (_currentTrack != null)
                  MiniPlayerWidget(
                    track: _currentTrack!,
                    isPlaying: _isPlaying,
                    currentTimeListenable: _currentTimeNotifier,
                    durationListenable: _durationNotifier,
                    maxWidth: constraints.maxWidth,
                    maxHeight: constraints.maxHeight,
                    topInset: mediaPadding.top,
                    bottomInset: mediaPadding.bottom,
                    onPlayPause: _onPlayPause,
                    onTap: (origin) => _onOpenFullPlayer(origin: origin),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
