import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/song.dart';

class LyricLine {
  const LyricLine(this.time, this.text);
  final Duration time;
  final String text;
}

class Lyrics {
  const Lyrics({this.synced = const [], this.plain = '', this.source = ''});
  final List<LyricLine> synced;
  final String plain;
  final String source;
  bool get isEmpty => synced.isEmpty && plain.trim().isEmpty;
}

/// Sumber berurutan: LRCLIB (tersinkron), LRCLIB search, lyrics.ovh.
class LyricsService {
  final _http = http.Client();
  final _cache = <String, Lyrics>{};
  static const _headers = {'User-Agent': 'MUZY/1.0'};

  static List<LyricLine> parseLrc(String lrc) {
    final stamp = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
    final lines = <LyricLine>[];
    for (final raw in lrc.split('\n')) {
      final matches = stamp.allMatches(raw).toList();
      if (matches.isEmpty) continue;
      final text = raw.substring(matches.last.end).trim();
      for (final m in matches) {
        final fraction = (m.group(3) ?? '0').padRight(3, '0');
        lines.add(LyricLine(
          Duration(
            minutes: int.parse(m.group(1)!),
            seconds: int.parse(m.group(2)!),
            milliseconds: int.parse(fraction),
          ),
          text,
        ));
      }
    }
    lines.sort((a, b) => a.time.compareTo(b.time));
    return lines;
  }

  static String cleanTitle(String t) => t
      .replaceAll(
          RegExp(
              r'[\(\[][^\)\]]*(official|video|audio|lyric|lirik|remaster|feat|ft\.)[^\)\]]*[\)\]]',
              caseSensitive: false),
          '')
      .trim();

  Future<dynamic> _get(Uri uri) async {
    try {
      final res = await _http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      return jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      return null;
    }
  }

  Lyrics? _fromLrclib(dynamic j) {
    if (j is! Map) return null;
    final synced = j['syncedLyrics'] as String?;
    final plain = j['plainLyrics'] as String?;
    final result = Lyrics(
      synced: synced == null ? const [] : parseLrc(synced),
      plain: plain ?? '',
      source: 'LRCLIB',
    );
    return result.isEmpty ? null : result;
  }

  Future<Lyrics> fetch(Song song) async {
    final cached = _cache[song.id];
    if (cached != null) return cached;

    final title = cleanTitle(song.title);
    final artist = song.artist.split(',').first.trim();
    final seconds = song.duration?.inSeconds;

    Lyrics? found = _fromLrclib(await _get(Uri.https('lrclib.net', '/api/get', {
      'track_name': title,
      'artist_name': artist,
      if (song.album.isNotEmpty) 'album_name': song.album,
      if (seconds != null) 'duration': '$seconds',
    })));

    if (found == null || found.synced.isEmpty) {
      final list = await _get(Uri.https('lrclib.net', '/api/search', {
        'track_name': title,
        'artist_name': artist,
      }));
      if (list is List) {
        // Hanya terima versi yang durasinya cocok agar sinkron tetap pas.
        for (final item in list.whereType<Map>()) {
          final d = (item['duration'] as num?)?.toDouble();
          if (seconds != null && d != null && (d - seconds).abs() > 4) {
            continue;
          }
          final candidate = _fromLrclib(item);
          if (candidate != null && candidate.synced.isNotEmpty) {
            found = candidate;
            break;
          }
          found ??= candidate;
        }
      }
    }

    if (found == null) {
      final j = await _get(Uri(
        scheme: 'https',
        host: 'api.lyrics.ovh',
        pathSegments: ['v1', artist, title],
      ));
      final text = j is Map ? j['lyrics'] as String? : null;
      if (text != null && text.trim().isNotEmpty) {
        found = Lyrics(plain: text.trim(), source: 'lyrics.ovh');
      }
    }

    // Kegagalan tidak disimpan, supaya bisa dicoba lagi.
    if (found != null) _cache[song.id] = found;
    return found ?? const Lyrics();
  }
}
