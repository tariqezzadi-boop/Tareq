import 'package:flutter/material.dart';
import '../../core/responsive/device_adaptation.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/track_entity.dart';
import '../../domain/usecases/filter_tracks_usecase.dart';
import '../widgets/water_droplet_route.dart';

class HomeScreen extends StatefulWidget {
  final List<TrackEntity> tracks;
  final TrackEntity? currentTrack;
  final bool hasSelectedTrack;
  final bool isPlaying;
  final bool isVip;
  final bool isArabic;
  final void Function(TrackEntity track, [Offset? tapOrigin]) onSelectTrack;
  final VoidCallback onOpenSubscriptions;
  final VoidCallback? onImportFiles;
  final bool hasMoreTracks;
  final bool isLoadingMore;
  final VoidCallback? onLoadMoreTracks;

  const HomeScreen({
    super.key,
    required this.tracks,
    required this.currentTrack,
    this.hasSelectedTrack = false,
    required this.isPlaying,
    required this.isVip,
    required this.isArabic,
    required this.onSelectTrack,
    required this.onOpenSubscriptions,
    this.onImportFiles,
    this.hasMoreTracks = false,
    this.isLoadingMore = false,
    this.onLoadMoreTracks,
  });

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  String _searchQuery = '';
  bool _isSearchOpen = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final FilterTracksUseCase _filterUseCase = FilterTracksUseCase();

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _closeSearch() {
    _searchFocusNode.unfocus();
    _searchController.clear();
    setState(() {
      _isSearchOpen = false;
      _searchQuery = '';
    });
  }

  bool handleSystemBack() {
    if (_isSearchOpen) {
      _closeSearch();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = AppColors.of(context);
    final adapt = DeviceAdaptation.of(context);
    final filteredTracks = _filterUseCase(
      tracks: widget.tracks,
      query: _searchQuery,
    );

    return GestureDetector(
      onTap: () {
        if (_isSearchOpen) {
          _searchFocusNode.unfocus();
          if (_searchQuery.trim().isEmpty) {
            _closeSearch();
          }
        }
      },
      behavior: HitTestBehavior.translucent,
      child: SafeArea(
        child: Stack(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (widget.hasMoreTracks &&
                    !widget.isLoadingMore &&
                    widget.onLoadMoreTracks != null &&
                    _searchQuery.trim().isEmpty &&
                    notification.metrics.maxScrollExtent > 0 &&
                    notification.metrics.pixels >=
                        notification.metrics.maxScrollExtent -
                            adapt.dp(320).clamp(240.0, 420.0)) {
                  widget.onLoadMoreTracks!();
                }
                return false;
              },
              child: ListView.builder(
                physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                padding: EdgeInsets.fromLTRB(
                  adapt.horizontalPadding,
                  adapt.dp(12).clamp(8.0, 18.0),
                  adapt.horizontalPadding,
                  adapt.dp(128).clamp(110.0, 152.0),
                ),
                itemCount: filteredTracks.length + 1 + (widget.isLoadingMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (widget.isLoadingMore && index == filteredTracks.length + 1) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.accent,
                          ),
                        ),
                      ),
                    );
                  }
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top header stays always visible ("Viorik" is never covered)
                      SizedBox(
                        height: 44,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Viorik',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.4,
                                color: colors.textPrimary,
                              ),
                            ),
                            Row(
                              children: [
                                if (widget.onImportFiles != null) ...[
                                  IconButton(
                                    tooltip: widget.isArabic ? 'استيراد صوتيات' : 'Import Audio',
                                    style: IconButton.styleFrom(
                                      backgroundColor: colors.surfaceLight,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        side: BorderSide(color: colors.border),
                                      ),
                                    ),
                                    icon: Icon(
                                      Icons.folder_open_rounded,
                                      color: colors.accent,
                                      size: 20,
                                    ),
                                    onPressed: widget.onImportFiles,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                IconButton(
                                  style: IconButton.styleFrom(
                                    backgroundColor: _isSearchOpen
                                        ? AppTheme.primaryPurple
                                        : colors.surfaceLight,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: BorderSide(
                                        color: _isSearchOpen
                                            ? AppTheme.primaryPurple
                                            : colors.border,
                                      ),
                                    ),
                                  ),
                                  icon: Icon(
                                    Icons.search,
                                    color: _isSearchOpen ? Colors.white : colors.accent,
                                    size: 20,
                                  ),
                                  onPressed: () {
                                    if (_isSearchOpen) {
                                      if (_searchQuery.trim().isEmpty) {
                                        _closeSearch();
                                      } else {
                                        _searchFocusNode.requestFocus();
                                      }
                                    } else {
                                      setState(() => _isSearchOpen = true);
                                      _searchFocusNode.requestFocus();
                                    }
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      Row(
                        children: [
                          Icon(Icons.music_note, color: colors.accent, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            '(${filteredTracks.length})',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: colors.textSecondary,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),
                    ],
                  );
                }

            final track = filteredTracks[index - 1];
            final isCurrent = widget.currentTrack?.id == track.id;
            final isHighlighted = isCurrent && widget.hasSelectedTrack;
            return RepaintBoundary(
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isHighlighted ? colors.surfaceLight : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  border: isHighlighted ? Border.all(color: AppTheme.primaryPurple) : null,
                ),
                child: WaterRippleSurface(
                  borderRadius: BorderRadius.circular(16),
                  onTap: (tapOrigin) {
                    widget.onSelectTrack(track, tapOrigin);
                    if (_isSearchOpen) {
                      _closeSearch();
                    }
                  },
                  child: ListTile(
                    leading: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: colors.iconWell,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.border),
                    ),
                    child: Icon(
                      Icons.music_note,
                      color: isHighlighted && widget.isPlaying ? colors.accent : colors.textMuted,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    track.title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isHighlighted ? FontWeight.w900 : FontWeight.bold,
                      color: isHighlighted ? colors.accent : colors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                    trailing: isHighlighted && widget.isPlaying
                        ? Icon(Icons.music_note, color: colors.accent, size: 18)
                        : null,
                  ),
                ),
              ),
            );
          },
              ),
            ),
            if (_isSearchOpen)
              Positioned(
                top: 60,
                left: 16,
                right: 16,
                child: GestureDetector(
                  key: const ValueKey('home_top_search'),
                  onTap: () {}, // Absorb taps inside search bar so empty-space dismiss ignores it
                  child: Material(
                    elevation: 10,
                    shadowColor: Colors.black54,
                    borderRadius: BorderRadius.circular(16),
                    color: colors.surface,
                    child: TextField(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      autofocus: true,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      style: TextStyle(fontSize: 13, color: colors.textPrimary),
                      decoration: InputDecoration(
                        hintText: widget.isArabic
                            ? 'ابحث عن أغنية أو فنان...'
                            : 'Search tracks, artists...',
                        hintStyle: TextStyle(color: colors.textMuted, fontSize: 12),
                        prefixIcon: Icon(Icons.search, color: colors.accent, size: 18),
                        suffixIcon: IconButton(
                          icon: Icon(Icons.close, color: colors.textMuted, size: 18),
                          onPressed: _closeSearch,
                        ),
                        filled: true,
                        fillColor: colors.surface,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: colors.accent),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: colors.accent),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: AppTheme.primaryPurple, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
