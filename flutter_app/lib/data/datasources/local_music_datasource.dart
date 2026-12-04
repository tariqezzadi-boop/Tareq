import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../domain/entities/track_entity.dart';
import '../../domain/entities/subscription_entity.dart';

class PlaylistResumeEntry {
  final String trackId;
  final int positionSeconds;

  const PlaylistResumeEntry({
    required this.trackId,
    required this.positionSeconds,
  });

  Map<String, dynamic> toJson() => {
        'trackId': trackId,
        'positionSeconds': positionSeconds,
      };

  factory PlaylistResumeEntry.fromJson(Map<String, dynamic> json) {
    return PlaylistResumeEntry(
      trackId: json['trackId']?.toString() ?? '',
      positionSeconds: (json['positionSeconds'] as int?) ?? 0,
    );
  }
}

class AudioSettingsData {
  final double speedRate;
  final double reverbMultiplier;
  final String equalizer;
  final String eqProfile;
  final List<double> customEqBands;
  final String audioQuality;
  final bool dataSaver;
  final bool newReleases;
  final bool privacyActivity;

  const AudioSettingsData({
    this.speedRate = 1.0,
    this.reverbMultiplier = 1.0,
    this.equalizer = 'normal',
    this.eqProfile = 'normal',
    this.customEqBands = const [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    this.audioQuality = '440Hz',
    this.dataSaver = false,
    this.newReleases = true,
    this.privacyActivity = false,
  });

  AudioSettingsData copyWith({
    double? speedRate,
    double? reverbMultiplier,
    String? equalizer,
    String? eqProfile,
    List<double>? customEqBands,
    String? audioQuality,
    bool? dataSaver,
    bool? newReleases,
    bool? privacyActivity,
  }) {
    return AudioSettingsData(
      speedRate: speedRate ?? this.speedRate,
      reverbMultiplier: reverbMultiplier ?? this.reverbMultiplier,
      equalizer: equalizer ?? this.equalizer,
      eqProfile: eqProfile ?? this.eqProfile,
      customEqBands: customEqBands ?? this.customEqBands,
      audioQuality: audioQuality ?? this.audioQuality,
      dataSaver: dataSaver ?? this.dataSaver,
      newReleases: newReleases ?? this.newReleases,
      privacyActivity: privacyActivity ?? this.privacyActivity,
    );
  }

  Map<String, dynamic> toJson() => {
        'speedRate': speedRate,
        'reverbMultiplier': reverbMultiplier,
        'equalizer': equalizer,
        'eqProfile': eqProfile,
        'customEqBands': customEqBands,
        'audioQuality': audioQuality,
        'dataSaver': dataSaver,
        'newReleases': newReleases,
        'privacyActivity': privacyActivity,
      };

  factory AudioSettingsData.fromJson(Map<String, dynamic> json) {
    final rawBands = (json['customEqBands'] as List?) ?? const [];
    final bands = List<double>.generate(
      9,
      (i) => i < rawBands.length
          ? ((rawBands[i] as num?)?.toDouble() ?? 0.0).clamp(-12.0, 12.0)
          : 0.0,
    );
    final rawQuality = json['audioQuality']?.toString();
    return AudioSettingsData(
      speedRate: ((json['speedRate'] as num?)?.toDouble() ?? 1.0).clamp(0.50, 1.50),
      reverbMultiplier:
          ((json['reverbMultiplier'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 2.0),
      equalizer: json['equalizer']?.toString() ?? 'normal',
      eqProfile: json['eqProfile']?.toString() ?? 'normal',
      customEqBands: bands,
      audioQuality: rawQuality == '432Hz' ? '432Hz' : '440Hz',
      dataSaver: json['dataSaver'] == true,
      newReleases: json['newReleases'] != false,
      privacyActivity: json['privacyActivity'] == true,
    );
  }
}

class PlaybackSessionData {
  final String? trackId;
  final int positionSeconds;
  final String? activePlaylistId;
  final bool isShuffle;
  final String repeatMode;
  final bool hasSelectedTrack;

  const PlaybackSessionData({
    this.trackId,
    this.positionSeconds = 0,
    this.activePlaylistId,
    this.isShuffle = false,
    this.repeatMode = 'off',
    this.hasSelectedTrack = false,
  });

  Map<String, dynamic> toJson() => {
        'trackId': trackId,
        'positionSeconds': positionSeconds,
        'activePlaylistId': activePlaylistId,
        'isShuffle': isShuffle,
        'repeatMode': repeatMode,
        'hasSelectedTrack': hasSelectedTrack,
      };

  factory PlaybackSessionData.fromJson(Map<String, dynamic> json) {
    final rawRepeat = json['repeatMode']?.toString();
    return PlaybackSessionData(
      trackId: json['trackId']?.toString(),
      positionSeconds: ((json['positionSeconds'] as num?)?.toInt() ?? 0).clamp(0, 86400),
      activePlaylistId: json['activePlaylistId']?.toString(),
      isShuffle: json['isShuffle'] == true,
      repeatMode: (rawRepeat == 'all' || rawRepeat == 'one') ? rawRepeat! : 'off',
      hasSelectedTrack: json['hasSelectedTrack'] == true,
    );
  }
}

class LocalMusicDataSource {
  static const String _playlistResumeKey = 'viorik_playlist_resume_v1';
  static const String _playlistsKey = 'viorik_playlists_v1';
  static const String _likedTracksKey = 'viorik_liked_tracks_v1';
  static const String _audioSettingsKey = 'viorik_audio_settings_v1';
  static const String _vipStatusKey = 'viorik_vip_status_v1';
  static const String _themePrefKey = 'viorik_theme_pref_v1';
  static const String _langPrefKey = 'viorik_lang_pref_v1';
  static const String _cachedTracksKey = 'viorik_cached_tracks_v1';
  static const String _cachedHasMoreKey = 'viorik_cached_tracks_has_more_v1';
  static const String _playbackSessionKey = 'viorik_playback_session_v1';

  final List<TrackEntity> _tracks = [
    const TrackEntity(
      id: 'track-1',
      title: 'Layl Casablanca (ليل كازا)',
      artist: 'Aswad Ensemble ft. Amine Noir',
      album: 'Maghreb Flow Vol. 1',
      duration: 214,
      genre: 'Moroccan Noir',
      isVipExclusive: false,
      lyrics: ['فـ دروب كازا فـ نص الليل', 'صوت المطر كينزل تقيل'],
    ),
    const TrackEntity(
      id: 'track-2',
      title: 'Obsidian Velvet',
      artist: 'Kira Vance',
      album: 'Purple Whispers',
      duration: 185,
      genre: 'Midnight Lo-Fi',
      isVipExclusive: false,
    ),
    const TrackEntity(
      id: 'track-3',
      title: 'Atlas Shadows (ظلال الأطلس)',
      artist: 'Yassine Alami',
      album: 'High Altitude Acoustics',
      duration: 242,
      genre: 'Acoustic Minimal',
      isVipExclusive: true,
    ),
    const TrackEntity(
      id: 'track-4',
      title: 'Sub-Zero 808',
      artist: 'Marrakesh Underground',
      album: 'Violet Basslines',
      duration: 172,
      genre: 'Trap Noir',
      isVipExclusive: false,
    ),
    const TrackEntity(
      id: 'track-5',
      title: 'Ethereal Silence',
      artist: 'Sora & The Void',
      album: 'Violet Echoes',
      duration: 260,
      genre: 'Ambient Noir',
      isVipExclusive: true,
    ),
    const TrackEntity(
      id: 'track-6',
      title: 'Tanger Moonlight (قمر طنجة)',
      artist: 'Zayd & Sawt L-Bahr',
      album: 'Strait Sessions',
      duration: 198,
      genre: 'Moroccan Noir',
      isVipExclusive: false,
    ),
  ];

  SubscriptionEntity _subscription = const SubscriptionEntity(
    isVip: false,
    planName: 'Viorik VIP Pass',
    priceFormatted: '\$2.00',
    renewsOn: 'Dec 4, 2026',
    memberId: 'VIORIK-VIP-2026-99',
  );

  List<TrackEntity> getTracks() => List.unmodifiable(_tracks);

  void addLocalTracks(List<TrackEntity> newTracks) {
    _tracks.insertAll(0, newTracks);
  }

  Future<SubscriptionEntity> getSubscription() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedVip = prefs.getBool(_vipStatusKey);
      if (savedVip != null) {
        _subscription = _subscription.copyWith(isVip: savedVip);
      }
    } catch (_) {}
    return _subscription;
  }

  Future<SubscriptionEntity> setVip(bool isVip) async {
    _subscription = _subscription.copyWith(isVip: isVip);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_vipStatusKey, isVip);
    } catch (_) {}
    return _subscription;
  }

  Future<List<Map<String, dynamic>>?> getStoredPlaylistsJson() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_playlistsKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveStoredPlaylistsJson(List<Map<String, dynamic>> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_playlistsKey, jsonEncode(items));
    } catch (_) {}
  }

  Future<Set<String>?> getLikedTrackIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_likedTracksKey);
      if (saved == null) return null;
      return saved.toSet();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLikedTrackIds(Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_likedTracksKey, ids.toList());
    } catch (_) {}
  }

  Future<AudioSettingsData> getAudioSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_audioSettingsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        return AudioSettingsData.fromJson(decoded);
      }
    } catch (_) {}
    return const AudioSettingsData();
  }

  Future<void> saveAudioSettings(AudioSettingsData settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_audioSettingsKey, jsonEncode(settings.toJson()));
    } catch (_) {}
  }

  Future<Map<String, PlaylistResumeEntry>> getPlaylistResumeMap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_playlistResumeKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (key, value) => MapEntry(
          key,
          PlaylistResumeEntry.fromJson(Map<String, dynamic>.from(value as Map)),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> savePlaylistResumeMap(Map<String, PlaylistResumeEntry> map) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(map.map((k, v) => MapEntry(k, v.toJson())));
      await prefs.setString(_playlistResumeKey, encoded);
    } catch (_) {}
  }

  Future<String> getThemePreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString(_themePrefKey);
      if (value == 'system' || value == 'light' || value == 'dark') {
        return value!;
      }
    } catch (_) {}
    return 'system';
  }

  Future<void> saveThemePreference(String pref) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themePrefKey, pref);
    } catch (_) {}
  }

  Future<String> getLanguagePreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString(_langPrefKey);
      if (value == 'system' || value == 'ar' || value == 'en') {
        return value!;
      }
    } catch (_) {}
    return 'system';
  }

  Future<void> saveLanguagePreference(String pref) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_langPrefKey, pref);
    } catch (_) {}
  }

  Future<List<TrackEntity>> getCachedTracks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cachedTracksKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map>()
          .map((item) {
            final m = Map<String, dynamic>.from(item);
            return TrackEntity(
              id: m['id']?.toString() ?? 'track',
              title: m['title']?.toString() ?? 'Unknown Track',
              artist: m['artist']?.toString() ?? '',
              album: m['album']?.toString() ?? '',
              duration: (m['duration'] as num?)?.toInt() ?? 180,
              genre: m['genre']?.toString() ?? 'Device',
              isVipExclusive: m['isVipExclusive'] == true,
              isLocal: m['isLocal'] != false,
              localFilePath: m['localFilePath']?.toString(),
            );
          })
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<bool?> getCachedTracksHasMore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey(_cachedHasMoreKey)) return null;
      return prefs.getBool(_cachedHasMoreKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCachedTracksHasMore(bool hasMore) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_cachedHasMoreKey, hasMore);
    } catch (_) {}
  }

  Future<void> saveCachedTracks(List<TrackEntity> tracks) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        tracks
            .where((t) => (t.localFilePath ?? '').isNotEmpty)
            .map(
              (t) => {
                'id': t.id,
                'title': t.title,
                'artist': t.artist,
                'album': t.album,
                'duration': t.duration,
                'genre': t.genre,
                'isVipExclusive': t.isVipExclusive,
                'isLocal': t.isLocal,
                'localFilePath': t.localFilePath,
              },
            )
            .toList(),
      );
      await prefs.setString(_cachedTracksKey, encoded);
    } catch (_) {}
  }

  Future<PlaybackSessionData> getPlaybackSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_playbackSessionKey);
      if (raw != null && raw.isNotEmpty) {
        return PlaybackSessionData.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map),
        );
      }
    } catch (_) {}
    return const PlaybackSessionData();
  }

  Future<void> savePlaybackSession(PlaybackSessionData session) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_playbackSessionKey, jsonEncode(session.toJson()));
    } catch (_) {}
  }
}
