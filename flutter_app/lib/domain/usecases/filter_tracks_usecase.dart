import '../entities/track_entity.dart';

class FilterTracksUseCase {
  List<TrackEntity> call({
    required List<TrackEntity> tracks,
    required String query,
  }) {
    final cleanQuery = query.trim().toLowerCase();
    if (cleanQuery.isEmpty) return tracks;

    return tracks.where((track) {
      return track.title.toLowerCase().contains(cleanQuery) ||
          track.artist.toLowerCase().contains(cleanQuery) ||
          track.album.toLowerCase().contains(cleanQuery);
    }).toList();
  }
}
