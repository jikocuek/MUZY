class Song {
  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.thumbnail,
    this.album = '',
    this.duration,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final String thumbnail;
  final Duration? duration;

  /// Gambar resolusi besar untuk layar pemutar.
  String get artwork {
    if (thumbnail.contains('googleusercontent.com') ||
        thumbnail.contains('ggpht.com')) {
      return thumbnail.replaceFirst(
          RegExp(r'=w\d+-h\d+.*$'), '=w720-h720-l90-rj');
    }
    return 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'thumbnail': thumbnail,
        'seconds': duration?.inSeconds,
      };

  factory Song.fromJson(Map<String, dynamic> j) => Song(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        artist: j['artist'] as String? ?? '',
        album: j['album'] as String? ?? '',
        thumbnail: j['thumbnail'] as String? ?? '',
        duration: j['seconds'] == null
            ? null
            : Duration(seconds: (j['seconds'] as num).toInt()),
      );
}

class Shelf {
  const Shelf(this.title, this.songs);
  final String title;
  final List<Song> songs;
}
