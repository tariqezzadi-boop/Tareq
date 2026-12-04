import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/track_entity.dart';
import '../widgets/water_droplet_route.dart';

class PlaylistModel {
  final String id;
  final String title;
  final List<String> trackIds;

  const PlaylistModel({
    required this.id,
    required this.title,
    required this.trackIds,
  });

  PlaylistModel copyWith({
    String? title,
    List<String>? trackIds,
  }) {
    return PlaylistModel(
      id: id,
      title: title ?? this.title,
      trackIds: trackIds ?? this.trackIds,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'trackIds': trackIds,
      };

  factory PlaylistModel.fromJson(Map<String, dynamic> json) {
    final rawIds = (json['trackIds'] as List?) ?? const [];
    return PlaylistModel(
      id: json['id']?.toString() ?? 'pl-custom',
      title: json['title']?.toString() ?? 'Playlist',
      trackIds: rawIds.map((e) => e.toString()).toList(),
    );
  }
}

class PlaylistsScreen extends StatefulWidget {
  final List<PlaylistModel> playlists;
  final List<TrackEntity> allTracks;
  final TrackEntity? currentTrack;
  final bool isPlaying;
  final bool isVip;
  final bool isArabic;
  final String? activePlaylistId;
  final void Function(PlaylistModel playlist) onTogglePlaylistPlayPause;
  final void Function(TrackEntity track, String playlistId) onSelectTrackFromPlaylist;
  final void Function(String playlistId, String trackId) onToggleTrackInPlaylist;
  final void Function(String title) onCreatePlaylist;
  final VoidCallback onPlayPause;
  final ValueChanged<Offset> onOpenFullPlayer;
  final VoidCallback onOpenSubscriptions;

  const PlaylistsScreen({
    super.key,
    required this.playlists,
    required this.allTracks,
    required this.currentTrack,
    required this.isPlaying,
    required this.isVip,
    required this.isArabic,
    required this.activePlaylistId,
    required this.onTogglePlaylistPlayPause,
    required this.onSelectTrackFromPlaylist,
    required this.onToggleTrackInPlaylist,
    required this.onCreatePlaylist,
    required this.onPlayPause,
    required this.onOpenFullPlayer,
    required this.onOpenSubscriptions,
  });

  @override
  State<PlaylistsScreen> createState() => PlaylistsScreenState();
}

class PlaylistsScreenState extends State<PlaylistsScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  String? _selectedPlaylistId;
  bool _isAddTracksOpen = false;
  bool _isNewPlaylistOpen = false;
  final TextEditingController _titleController = TextEditingController();

  bool handleSystemBack() {
    if (_isAddTracksOpen) {
      setState(() => _isAddTracksOpen = false);
      return true;
    }
    if (_selectedPlaylistId != null) {
      setState(() {
        _selectedPlaylistId = null;
        _isAddTracksOpen = false;
      });
      return true;
    }
    if (_isNewPlaylistOpen) {
      setState(() => _isNewPlaylistOpen = false);
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  List<TrackEntity> _resolveTracks(PlaylistModel playlist) {
    final map = {for (final t in widget.allTracks) t.id: t};
    return playlist.trackIds
        .map((id) => map[id])
        .whereType<TrackEntity>()
        .toList();
  }

  bool _isPlaylistActive(PlaylistModel playlist) {
    if (widget.activePlaylistId != playlist.id || widget.currentTrack == null) {
      return false;
    }
    return playlist.trackIds.contains(widget.currentTrack!.id);
  }

  void _createPlaylist() {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    widget.onCreatePlaylist(title);
    _titleController.clear();
    setState(() => _isNewPlaylistOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = AppColors.of(context);
    final selectedPlaylist = _selectedPlaylistId != null
        ? widget.playlists.cast<PlaylistModel?>().firstWhere(
              (p) => p?.id == _selectedPlaylistId,
              orElse: () => null,
            )
        : null;

    if (selectedPlaylist != null) {
      return _buildPlaylistDetailView(context, selectedPlaylist, colors);
    }

    return SafeArea(
      child: ListView(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 128),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.isArabic ? 'قوائم التشغيل' : 'PLAYLISTS',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: colors.textPrimary,
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryPurple,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                onPressed: () {
                  setState(() => _isNewPlaylistOpen = !_isNewPlaylistOpen);
                },
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  widget.isArabic ? 'قائمة جديدة' : 'New Playlist',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          if (_isNewPlaylistOpen) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                children: [
                  TextField(
                    controller: _titleController,
                    style: TextStyle(fontSize: 13, color: colors.textPrimary),
                    decoration: InputDecoration(
                      hintText: widget.isArabic ? 'اسم القائمة الجديدة...' : 'Playlist title...',
                      hintStyle: TextStyle(color: colors.textMuted, fontSize: 12),
                      filled: true,
                      fillColor: colors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => setState(() => _isNewPlaylistOpen = false),
                        child: Text(widget.isArabic ? 'إلغاء' : 'Cancel'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryPurple,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _createPlaylist,
                        child: Text(widget.isArabic ? 'إنشاء' : 'Create'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (widget.playlists.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                children: [
                  Icon(Icons.queue_music_rounded, color: colors.accent, size: 34),
                  const SizedBox(height: 10),
                  Text(
                    widget.isArabic
                        ? 'لا توجد قوائم تشغيل بعد'
                        : 'No playlists yet',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.isArabic
                        ? 'اضغط على "قائمة جديدة" لإنشاء قائمتك الأولى.'
                        : 'Tap "New Playlist" above to create your first mix.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
                ],
              ),
            )
          else
            ...widget.playlists.map((pl) {
              final plTracks = _resolveTracks(pl);
              final isActivePl = _isPlaylistActive(pl);
              final isPlPlaying = isActivePl && widget.isPlaying;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: isActivePl ? colors.surfaceLight : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  border: isActivePl
                      ? Border.all(color: AppTheme.primaryPurple)
                      : null,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    setState(() {
                      _selectedPlaylistId = pl.id;
                      _isAddTracksOpen = false;
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () => widget.onTogglePlaylistPlayPause(pl),
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: isPlPlaying ? AppTheme.primaryPurple : colors.surfaceLight,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isPlPlaying ? AppTheme.primaryPurple : colors.border,
                              ),
                            ),
                            child: Icon(
                              isPlPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              color: isPlPlaying ? Colors.white : colors.accent,
                              size: 22,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                pl.title,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: isActivePl ? colors.accent : colors.textPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '(${plTracks.length})',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.textMuted,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildPlaylistDetailView(
    BuildContext context,
    PlaylistModel playlist,
    AppColors colors,
  ) {
    final plTracks = _resolveTracks(playlist);
    final isActivePl = _isPlaylistActive(playlist);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v.abs() > 160) {
          setState(() {
            _selectedPlaylistId = null;
            _isAddTracksOpen = false;
          });
        }
      },
      child: SafeArea(
        child: ListView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _selectedPlaylistId = null;
                      _isAddTracksOpen = false;
                    });
                  },
                  icon: Icon(Icons.arrow_back, color: colors.accent, size: 18),
                  label: Text(
                    widget.isArabic ? 'رجوع' : 'Back',
                    style: TextStyle(
                      color: colors.accent,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: _isAddTracksOpen
                        ? AppTheme.primaryPurple
                        : colors.surfaceLight,
                    foregroundColor: _isAddTracksOpen ? Colors.white : colors.accent,
                    side: BorderSide(color: colors.border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => setState(() => _isAddTracksOpen = !_isAddTracksOpen),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(
                    widget.isArabic ? 'إضافة أغاني' : 'Add Tracks',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            if (_isAddTracksOpen) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.border),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: widget.allTracks.length,
                    itemBuilder: (context, idx) {
                      final track = widget.allTracks[idx];
                      final included = playlist.trackIds.contains(track.id);
                      return ListTile(
                        dense: true,
                        onTap: () => widget.onToggleTrackInPlaylist(playlist.id, track.id),
                        title: Text(
                          track.title,
                          style: TextStyle(fontSize: 12, color: colors.textPrimary),
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Icon(
                          included ? Icons.check_circle : Icons.add_circle_outline,
                          color: colors.accent,
                          size: 20,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          const SizedBox(height: 10),
          if (plTracks.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.border),
              ),
              child: Text(
                widget.isArabic ? 'لا توجد أغاني في هذه القائمة بعد' : 'No tracks in this playlist yet',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
            )
          else
            ...plTracks.map((track) {
              final isCurrent = widget.currentTrack?.id == track.id && isActivePl;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isCurrent ? colors.surfaceLight : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  border: isCurrent
                      ? Border.all(color: AppTheme.primaryPurple)
                      : null,
                ),
                child: WaterRippleSurface(
                  borderRadius: BorderRadius.circular(16),
                  onTap: (tapOrigin) {
                    if (isCurrent && widget.isPlaying) {
                      widget.onOpenFullPlayer(tapOrigin);
                    } else if (isCurrent) {
                      widget.onPlayPause();
                    } else {
                      widget.onSelectTrackFromPlaylist(track, playlist.id);
                    }
                  },
                  child: ListTile(
                    leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.iconWell,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.border),
                    ),
                    child: Icon(
                      Icons.music_note,
                      color: isCurrent && widget.isPlaying ? colors.accent : colors.textMuted,
                      size: 18,
                    ),
                  ),
                  title: Text(
                    track.title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isCurrent ? FontWeight.w900 : FontWeight.bold,
                      color: isCurrent ? colors.accent : colors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                    trailing: isCurrent
                        ? Icon(
                            widget.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            color: colors.accent,
                            size: 22,
                          )
                        : null,
                  ),
                ),
              );
            }),
        ],
      ),
      ),
    );
  }
}
