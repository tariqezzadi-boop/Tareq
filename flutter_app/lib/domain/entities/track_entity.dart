class TrackEntity {
  final String id;
  final String title;
  final String artist;
  final String album;
  final int duration; // in seconds
  final String genre;
  final bool isVipExclusive;
  final bool isLocal;
  final String? localFilePath;
  final List<String> lyrics;

  const TrackEntity({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.genre,
    this.isVipExclusive = false,
    this.isLocal = false,
    this.localFilePath,
    this.lyrics = const [],
  });

  String get formattedDuration {
    final mins = duration ~/ 60;
    final secs = duration % 60;
    final secsStr = secs < 10 ? '0$secs' : '$secs';
    return '$mins:$secsStr';
  }
}
