import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/song.dart';
import 'ytmusic.dart';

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

class LyricsQuery {
  const LyricsQuery(this.title, this.artist);
  final String title;
  final String artist;
}

/// Sumber lirik, dicoba paralel lalu dipilih yang terbaik:
/// LRCLIB (tepat, pencarian, bebas), NetEase, YouTube Music, lyrics.ovh.
class LyricsService {
  LyricsService(this._yt);

  final YtMusic _yt;
  final _http = http.Client();
  final _cache = <String, Lyrics>{};
  final _inflight = <String, Future<Lyrics>>{};
  static const _headers = {'User-Agent': 'MUZY/1.2'};

  // ---------------------------------------------------------------- parsing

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
            milliseconds: int.parse(fraction.substring(0, 3)),
          ),
          text,
        ));
      }
    }
    lines.sort((a, b) => a.time.compareTo(b.time));
    return lines;
  }

  static String cleanTitle(String t) {
    var s = t.replaceAll(
        RegExp(
            r'[\(\[\{][^\)\]\}]*(official|video|audio|lyric|lirik|remaster|feat|ft\.|live|visualizer|clip|mv|hd|4k)[^\)\]\}]*[\)\]\}]',
            caseSensitive: false),
        '');
    s = s.replaceAll(
        RegExp(r'\s+(feat\.?|ft\.?|featuring)\s+.*$', caseSensitive: false),
        '');
    s = s.replaceAll(
        RegExp(r'\s*[-–|]\s*(official|lyrics?|lirik|audio|video|topic).*$',
            caseSensitive: false),
        '');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Variasi judul/artis, karena judul YouTube sering berformat "Artis - Judul".
  static List<LyricsQuery> queries(Song song) {
    final title = cleanTitle(song.title);
    final artists = song.artist
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && e != 'Tidak diketahui')
        .toList();
    final first = artists.isEmpty ? '' : artists.first;
    final out = <LyricsQuery>[LyricsQuery(title, first)];
    final dash = RegExp(r'\s[-–]\s').firstMatch(title);
    if (dash != null) {
      final left = title.substring(0, dash.start).trim();
      final right = title.substring(dash.end).trim();
      if (right.isNotEmpty) {
        out.add(LyricsQuery(right, left.isEmpty ? first : left));
        out.add(LyricsQuery(right, first));
      }
    }
    if (artists.length > 1) out.add(LyricsQuery(title, artists[1]));
    out.add(LyricsQuery(title, ''));
    final seen = <String>{};
    return out.where((q) => seen.add('${q.title}|${q.artist}')).toList();
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u00C0-\uFFFF]+'), '');

  // ------------------------------------------------------------------- http

  Future<dynamic> _get(Uri uri, {Map<String, String>? headers}) async {
    try {
      final res = await _http
          .get(uri, headers: {..._headers, ...?headers})
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      return jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      return null;
    }
  }

  Future<T?> _safe<T>(Future<T?> f) async {
    try {
      return await f;
    } catch (_) {
      return null;
    }
  }

  // ----------------------------------------------------------------- LRCLIB

  Lyrics? _fromLrclib(dynamic j) {
    if (j is! Map || j['instrumental'] == true) return null;
    final synced = j['syncedLyrics'] as String?;
    final plain = j['plainLyrics'] as String?;
    final result = Lyrics(
      synced: synced == null ? const [] : parseLrc(synced),
      plain: plain ?? '',
      source: 'LRCLIB',
    );
    return result.isEmpty ? null : result;
  }

  /// Memilih versi tersinkron yang durasinya paling cocok; bila tidak ada,
  /// jatuh ke teks biasa agar sinkron tidak meleset.
  Lyrics? _bestFromList(List<dynamic> items, int? seconds) {
    Lyrics? bestSynced;
    var bestDiff = double.infinity;
    Lyrics? plainBest;
    for (final item in items.whereType<Map>()) {
      final cand = _fromLrclib(item);
      if (cand == null) continue;
      final d = (item['duration'] as num?)?.toDouble();
      final diff = (seconds == null || d == null) ? 0.0 : (d - seconds).abs();
      if (cand.synced.isNotEmpty && diff <= 6) {
        if (diff < bestDiff) {
          bestSynced = cand;
          bestDiff = diff;
        }
      } else if (cand.plain.trim().isNotEmpty) {
        plainBest ??= Lyrics(plain: cand.plain, source: 'LRCLIB');
      }
    }
    return bestSynced ?? plainBest;
  }

  Future<Lyrics?> _lrclibGet(LyricsQuery q, Song song) async {
    if (q.artist.isEmpty) return null;
    final seconds = song.duration?.inSeconds;
    return _fromLrclib(await _get(Uri.https('lrclib.net', '/api/get', {
      'track_name': q.title,
      'artist_name': q.artist,
      if (song.album.isNotEmpty) 'album_name': song.album,
      if (seconds != null) 'duration': '$seconds',
    })));
  }

  Future<Lyrics?> _lrclibSearch(LyricsQuery q, Song song) async {
    final list = await _get(Uri.https('lrclib.net', '/api/search', {
      'track_name': q.title,
      if (q.artist.isNotEmpty) 'artist_name': q.artist,
    }));
    return (list is List)
        ? _bestFromList(list, song.duration?.inSeconds)
        : null;
  }

  Future<Lyrics?> _lrclibFree(LyricsQuery q, Song song) async {
    final list = await _get(Uri.https('lrclib.net', '/api/search', {
      'q': '${q.artist} ${q.title}'.trim(),
    }));
    return (list is List)
        ? _bestFromList(list, song.duration?.inSeconds)
        : null;
  }

  // ----------------------------------------------------------------- NetEase

  Future<Lyrics?> _netease(LyricsQuery q, Song song) async {
    const headers = {'Referer': 'https://music.163.com/'};
    final res = await _get(
      Uri.https('music.163.com', '/api/search/get/web', {
        'csrf_token': '',
        's': '${q.artist} ${q.title}'.trim(),
        'type': '1',
        'offset': '0',
        'total': 'true',
        'limit': '8',
      }),
      headers: headers,
    );
    if (res is! Map) return null;
    final result = res['result'];
    if (result is! Map) return null;
    final songs = result['songs'];
    if (songs is! List) return null;

    final want = _norm(q.title);
    final seconds = song.duration?.inSeconds;
    Map? match;
    for (final item in songs.whereType<Map>()) {
      final name = _norm('${item['name'] ?? ''}');
      final ms = (item['duration'] as num?)?.toInt();
      final okTitle =
          name.isNotEmpty && (name.contains(want) || want.contains(name));
      final okTime =
          seconds == null || ms == null || (ms / 1000 - seconds).abs() <= 6;
      if (okTitle && okTime) {
        match = item;
        break;
      }
    }
    if (match == null) return null;

    final lyric = await _get(
      Uri.https('music.163.com', '/api/song/lyric', {
        'id': '${match['id']}',
        'lv': '1',
        'kv': '1',
        'tv': '-1',
      }),
      headers: headers,
    );
    if (lyric is! Map) return null;
    final lrc = lyric['lrc'];
    if (lrc is! Map) return null;
    final text = lrc['lyric'];
    if (text is! String || text.trim().isEmpty) return null;
    final credit = RegExp(r'^(作词|作曲|编曲|制作人|词|曲)\s*[:：]');
    final synced =
        parseLrc(text).where((l) => !credit.hasMatch(l.text)).toList();
    if (synced.length >= 4) {
      return Lyrics(synced: synced, source: 'NetEase');
    }
    return null;
  }

  // ---------------------------------------------------------- teks biasa

  Future<Lyrics?> _youtube(Song song) async {
    final text = await _yt.lyrics(song.id);
    if (text == null || text.trim().isEmpty) return null;
    return Lyrics(plain: text.trim(), source: 'YouTube Music');
  }

  Future<Lyrics?> _ovh(LyricsQuery q) async {
    if (q.artist.isEmpty) return null;
    final j = await _get(Uri(
      scheme: 'https',
      host: 'api.lyrics.ovh',
      pathSegments: ['v1', q.artist, q.title],
    ));
    if (j is! Map) return null;
    final text = j['lyrics'];
    if (text is! String || text.trim().isEmpty) return null;
    return Lyrics(plain: text.trim(), source: 'lyrics.ovh');
  }

  // ------------------------------------------------------------------ utama

  Future<Lyrics> fetch(Song song, {bool force = false}) {
    if (force) _cache.remove(song.id);
    final cached = _cache[song.id];
    if (cached != null) return Future.value(cached);
    return _inflight.putIfAbsent(
      song.id,
      () => _run(song).whenComplete(() => _inflight.remove(song.id)),
    );
  }

  Future<Lyrics> _run(Song song) async {
    final qs = queries(song);
    // Teks YouTube Music diminta sejak awal supaya tidak menunggu belakangan.
    final yt = _safe(_youtube(song));
    Lyrics? plain;

    for (var i = 0; i < qs.length && i < 4; i++) {
      final q = qs[i];
      final results = await Future.wait<Lyrics?>([
        if (i == 0) _safe(_lrclibGet(q, song)),
        _safe(_lrclibSearch(q, song)),
        _safe(_lrclibFree(q, song)),
        _safe(_netease(q, song)),
      ]);
      for (final r in results) {
        if (r != null && r.synced.isNotEmpty) return _keep(song, r);
      }
      plain ??= results.whereType<Lyrics>().firstOrNull;
    }

    plain ??= await yt;
    if (plain == null) {
      for (final q in qs.take(3)) {
        plain = await _safe(_ovh(q));
        if (plain != null) break;
      }
    }
    return plain == null ? const Lyrics() : _keep(song, plain);
  }

  Lyrics _keep(Song song, Lyrics value) {
    if (_cache.length >= 80) _cache.remove(_cache.keys.first);
    return _cache[song.id] = value;
  }
}
