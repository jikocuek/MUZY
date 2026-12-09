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

/// Sumber lirik. Tersinkron dicari dulu (LRCLIB, NetEase); bila tidak ada,
/// teks lengkap dari LRCLIB, Genius, YouTube Music, lyrics.ovh, lalu
/// Chordtela (khusus lagu Indonesia, chord dibuang).
class LyricsService {
  LyricsService(this._yt);

  final YtMusic _yt;
  final _http = http.Client();
  final _cache = <String, Lyrics>{};
  final _inflight = <String, Future<Lyrics>>{};
  static const _headers = {'User-Agent': 'MUZY/1.3'};
  static const _browser = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) '
            'Chrome/124.0 Mobile Safari/537.36',
    'Accept-Language': 'id,en;q=0.8',
  };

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


  Future<String?> _getText(Uri uri, {Map<String, String>? headers}) async {
    try {
      final res = await _http
          .get(uri, headers: {..._browser, ...?headers})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      return utf8.decode(res.bodyBytes, allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  static String _unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .replaceAllMapped(RegExp(r'&#(\d+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!)));

  /// HTML -> teks: <br> jadi baris baru, tag lain dibuang.
  static String _htmlToText(String html) => _unescape(html
          .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'</(p|div|li)>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'<[^>]+>'), ''))
      .replaceAll('\r', '');

  /// Isi dari <div ...marker...> sampai penutupnya (hitung kedalaman).
  static List<String> _divBlocks(String html, String marker) {
    final out = <String>[];
    var from = 0;
    while (true) {
      final at = html.indexOf(marker, from);
      if (at < 0) break;
      final open = html.indexOf('>', at);
      if (open < 0) break;
      var depth = 1;
      var i = open + 1;
      final tag = RegExp(r'<(/?)div\b[^>]*>', caseSensitive: false);
      for (final m in tag.allMatches(html.substring(open + 1))) {
        depth += m.group(1) == '/' ? -1 : 1;
        if (depth == 0) {
          out.add(html.substring(i, open + 1 + m.start));
          from = open + 1 + m.end;
          break;
        }
      }
      if (depth != 0) break;
    }
    return out;
  }

  static String _tidy(String text) {
    final lines = text
        .split('\n')
        .map((l) => l.trimRight())
        // Penanda bagian seperti [Verse 1] / [Chorus] tidak ikut ditampilkan.
        .where((l) => !RegExp(r'^\s*\[[^\]]{1,40}\]\s*$').hasMatch(l))
        .toList();
    return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  // ------------------------------------------------------------------ Genius

  Future<Lyrics?> _genius(LyricsQuery q) async {
    final res = await _get(
      Uri.https('genius.com', '/api/search/multi', {
        'per_page': '6',
        'q': '${q.artist} ${q.title}'.trim(),
      }),
      headers: _browser,
    );
    if (res is! Map) return null;
    final sections = (res['response'] as Map?)?['sections'];
    if (sections is! List) return null;

    final want = _norm(q.title);
    final who = _norm(q.artist);
    String? url;
    for (final sec in sections.whereType<Map>()) {
      if (sec['type'] != 'song' && sec['type'] != 'top_hit') continue;
      for (final hit in (sec['hits'] as List? ?? const []).whereType<Map>()) {
        final r = hit['result'];
        if (r is! Map || r['lyrics_state'] != 'complete') continue;
        final title = _norm('${r['title'] ?? ''}');
        final artist = _norm('${(r['primary_artist'] as Map?)?['name'] ?? ''}');
        final okTitle =
            title.isNotEmpty && (title.contains(want) || want.contains(title));
        final okArtist = who.isEmpty ||
            artist.contains(who) ||
            who.contains(artist) ||
            title.contains(who);
        if (okTitle && okArtist) {
          url = r['url'] as String?;
          break;
        }
      }
      if (url != null) break;
    }
    if (url == null) return null;

    final page = await _getText(Uri.parse(url));
    if (page == null) return null;
    final blocks = _divBlocks(page, 'data-lyrics-container="true"');
    if (blocks.isEmpty) return null;
    final text = _tidy(blocks.map(_htmlToText).join('\n'));
    return text.length < 40 ? null : Lyrics(plain: text, source: 'Genius');
  }

  // --------------------------------------------------------------- Chordtela

  static final _chordToken =
      RegExp(r'^[A-G][#b]?(m|maj|min|dim|aug|sus|add)?\d*(/[A-G][#b]?)?$');

  static bool _isChordLine(String line) {
    final tokens = line.trim().split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    if (tokens.isEmpty) return false;
    return tokens.every((t) => _chordToken.hasMatch(t) || t == '|' || t == 'x');
  }

  Future<Lyrics?> _chordtela(LyricsQuery q) async {
    if (q.artist.isEmpty) return null;
    final search = await _getText(Uri.https(
        'www.chordtela.com', '/', {'s': '${q.artist} ${q.title}'.trim()}));
    if (search == null) return null;

    final want = _norm(q.title);
    final who = _norm(q.artist);
    String? link;
    for (final m in RegExp(
            r'<a[^>]+href="(https?://(?:www\.)?chordtela\.com/[^"#?]+)"[^>]*>(.*?)</a>',
            caseSensitive: false,
            dotAll: true)
        .allMatches(search)) {
      final label = _norm(_htmlToText(m.group(2)!));
      if (label.contains(want) && label.contains(who)) {
        link = m.group(1);
        break;
      }
    }
    if (link == null) return null;

    final page = await _getText(Uri.parse(link));
    if (page == null) return null;
    final pre = RegExp(r'<pre[^>]*>(.*?)</pre>',
            caseSensitive: false, dotAll: true)
        .allMatches(page)
        .map((m) => _htmlToText(m.group(1)!))
        .join('\n');
    if (pre.trim().isEmpty) return null;
    final words =
        pre.split('\n').where((l) => !_isChordLine(l)).join('\n');
    final text = _tidy(words);
    return text.length < 40 ? null : Lyrics(plain: text, source: 'Chordtela');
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
    final genius = _safe(_genius(qs.first));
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

    plain ??= await genius;
    if (plain == null && qs.length > 1) plain = await _safe(_genius(qs[1]));
    plain ??= await yt;
    if (plain == null) {
      for (final q in qs.take(3)) {
        plain = await _safe(_ovh(q));
        if (plain != null) break;
      }
    }
    if (plain == null) {
      for (final q in qs.take(3)) {
        plain = await _safe(_chordtela(q));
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
