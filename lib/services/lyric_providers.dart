import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/song.dart';
import 'lyric_models.dart';
import 'ytmusic.dart';

/// Hasil identifikasi BiniLyrics: ISRC rekaman dan alamat dokumen liriknya.
class BiniHit {
  const BiniHit({this.isrc, this.lyricsUrl});
  final String? isrc;
  final String? lyricsUrl;
}

class _Hit {
  const _Hit({this.title, this.artist, this.duration, this.isrc, this.lyricsUrl});
  final String? title;
  final String? artist;
  final double? duration;
  final String? isrc;
  final String? lyricsUrl;
}

/// Semua penyedia lirik. Daftar dan cara kerjanya diambil dari BitChord
/// (GPLv3, https://github.com/kushagrasinghx/BitChord) lalu ditulis ulang
/// dalam Dart, ditambah NetEase, lyrics.ovh, dan Chordtela.
/// Semuanya hanya memberi tahap baris (tanpa sorot per kata).
class LyricProviders {
  LyricProviders(this._yt);

  final YtMusic _yt;
  final _http = http.Client();

  static const _agent = 'MUZY/1.4';
  static const _browser = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) '
            'Chrome/124.0 Mobile Safari/537.36',
    'Accept-Language': 'id,en;q=0.8',
    'Accept': 'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8',
  };

  // ------------------------------------------------------------------- http

  Future<String?> _text(String url,
      {Map<String, String>? headers, int seconds = 7}) async {
    try {
      final res = await _http.get(Uri.parse(url), headers: {
        'User-Agent': _agent,
        'Accept': 'application/json',
        ...?headers,
      }).timeout(Duration(seconds: seconds));
      if (res.statusCode != 200) return null;
      return utf8.decode(res.bodyBytes, allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  Future<dynamic> _json(String url, {Map<String, String>? headers}) async {
    final body = await _text(url, headers: headers);
    if (body == null) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  static String _url(String base, Map<String, String> query) =>
      Uri.parse(base).replace(queryParameters: query).toString();

  static String? _s(dynamic v) => v == null ? null : (v is String ? v : '$v');

  static int? _int(dynamic v) =>
      v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

  // ----------------------------------------------------------- normalisasi

  static String _fold(String s) {
    const from = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿ';
    const to = 'aaaaaaceeeeiiiinooooouuuuyy';
    final b = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      final c = String.fromCharCode(r);
      final i = from.indexOf(c);
      b.write(i >= 0 ? to[i] : c);
    }
    return b.toString();
  }

  static final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

  static String norm(String s) =>
      _fold(s).replaceAll(_nonWord, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  static final _bracketed = RegExp(r'[(\[][^)\]]*[)\]]');
  static final _artistSplit = RegExp(
      r'\s*(?:,|&|;|/|\s+and\s+|\s+x\s+|\s+with\s+|\s+feat\.?\s+|\s+ft\.?\s+)\s*',
      caseSensitive: false);
  static const _versionWords = {
    'live', 'remix', 'remixed', 'mix', 'acoustic', 'unplugged',
    'instrumental', 'karaoke', 'cappella', 'acapella', 'demo', 'edit',
    'version', 'cover', 'sped', 'slowed', 'reverb', 'nightcore', 'lofi',
    'orchestral', 'extended',
  };

  static String _core(String title) {
    final head = title.replaceAll(_bracketed, ' ').split(' - ').first;
    final n = norm(head);
    return n.isEmpty ? norm(title) : n;
  }

  static Set<String> _version(String title) {
    final extras = _bracketed.allMatches(title).map((m) => m.group(0)).join(' ');
    final tail = title.contains(' - ') ? title.split(' - ').skip(1).join(' ') : '';
    return norm('$extras $tail')
        .split(' ')
        .where(_versionWords.contains)
        .toSet();
  }

  static Set<String> _artists(String artist) => artist
      .split(_artistSplit)
      .map(norm)
      .where((e) => e.isNotEmpty)
      .toSet();

  static final _isrcRe = RegExp(r'^[A-Z]{2}[A-Z0-9]{3}\d{7}$');

  static String? _lrcRedDoc(String isrc) {
    final v = isrc.trim().toUpperCase();
    return _isrcRe.hasMatch(v) ? 'https://lrc.red/s/$v.ttml' : null;
  }

  /// Hit terbaik: judul inti, versi, artis, dan durasi (±3 dtk) harus cocok.
  static _Hit? _best(List<_Hit> hits, String title, String artist, int ms) {
    final wantTitle = _core(title);
    final wantVersion = _version(title);
    final wantArtists = _artists(artist);
    final seconds = ms / 1000.0;
    _Hit? best;
    var bestDistance = double.infinity;
    for (final h in hits) {
      final name = h.title;
      if (name == null || h.isrc == null || _lrcRedDoc(h.isrc!) == null) {
        continue;
      }
      if (_core(name) != wantTitle) continue;
      final v = _version(name);
      if (v.length != wantVersion.length || !v.containsAll(wantVersion)) {
        continue;
      }
      if (wantArtists.isNotEmpty &&
          !_artists(h.artist ?? '').any(wantArtists.contains)) {
        continue;
      }
      final d = (ms > 0 && h.duration != null)
          ? (h.duration! - seconds).abs()
          : 0.0;
      if (d > 3) continue;
      if (d < bestDistance) {
        best = h;
        bestDistance = d;
      }
    }
    return best;
  }

  // ---------------------------------------------------------------- hasil

  static final _instrumental = RegExp(r'纯音乐.*欣赏');

  static Lyrics? _wrap(List<LyricLine> lines, String source) {
    final sung = lines.where((l) => l.text.trim().isNotEmpty).toList();
    if (sung.isEmpty) return null;
    if (sung.every((l) => _instrumental.hasMatch(l.text))) return null;
    if (lines.any((l) => l.time > Duration.zero)) {
      return Lyrics(synced: lines, source: source);
    }
    return Lyrics(plain: sung.map((l) => l.text.trim()).join('\n'), source: source);
  }

  static List<LyricLine> _plainLines(String text) => [
        for (final l in text.split('\n'))
          if (l.trim().isNotEmpty) LyricLine(Duration.zero, l.trim()),
      ];

  // ------------------------------------------------------------------ TTML

  static final _skipRole =
      RegExp(r'ttm:role="x-(?:translation|roman|bg)"', caseSensitive: false);

  /// Buang <span> terjemahan, romanisasi, dan vokal latar beserta isinya.
  static String _dropRoleSpans(String s) {
    final tag = RegExp(r'<(/?)span\b[^>]*>', caseSensitive: false);
    final buf = StringBuffer();
    var pos = 0, depth = 0, skipDepth = 0;
    for (final m in tag.allMatches(s)) {
      if (skipDepth == 0) buf.write(s.substring(pos, m.start));
      if (m.group(1) != '/') {
        depth++;
        if (skipDepth == 0 && _skipRole.hasMatch(m.group(0)!)) {
          skipDepth = depth;
        }
      } else {
        if (skipDepth != 0 && depth == skipDepth) skipDepth = 0;
        depth--;
      }
      pos = m.end;
    }
    if (skipDepth == 0) buf.write(s.substring(pos));
    return buf.toString();
  }

  static int? _ttmlTime(String? value) {
    final raw = value?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (raw.endsWith('ms')) {
      return double.tryParse(raw.substring(0, raw.length - 2))?.round();
    }
    final parts = (raw.endsWith('s') ? raw.substring(0, raw.length - 1) : raw)
        .split(':');
    final nums = parts.map(double.tryParse).toList();
    if (nums.any((e) => e == null) || nums.isEmpty || nums.length > 3) {
      return null;
    }
    var seconds = 0.0;
    for (final n in nums) {
      seconds = seconds * 60 + n!;
    }
    return (seconds * 1000).round();
  }

  /// TTML (Apple Music) -> baris. Waktu per kata/suku kata dilebur ke baris.
  static List<LyricLine> parseTtml(String ttml) {
    final out = <LyricLine>[];
    final para = RegExp(r'<p\b([^>]*)>(.*?)</p>',
        caseSensitive: false, dotAll: true);
    for (final m in para.allMatches(ttml)) {
      final attrs = m.group(1)!;
      final inner = m.group(2)!;
      var begin = _ttmlTime(
          RegExp(r'\bbegin="([^"]+)"').firstMatch(attrs)?.group(1));
      begin ??= _ttmlTime(
          RegExp(r'\bbegin="([^"]+)"').firstMatch(inner)?.group(1));
      if (begin == null) continue;
      final text = decodeEntities(_dropRoleSpans(inner)
              .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ')
              .replaceAll(RegExp(r'<[^>]+>'), ''))
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (text.isEmpty) continue;
      out.add(LyricLine(Duration(milliseconds: begin), text));
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  Future<List<LyricLine>?> _ttmlDoc(String url) async {
    final body = await _text(url);
    if (body == null) return null;
    final lines = parseTtml(body);
    return lines.isEmpty ? null : lines;
  }

  // ------------------------------------------- jawaban penyedia (JSON/LRC)

  static final _karaokeLine = RegExp(r'^\[(\d{1,8}),(\d{1,8})\](.*)$');
  static final _karaokeWord = RegExp(r'\(\d{1,8},\d{1,8}(?:,\d{1,8})?\)');

  static String _karaokeContent(String raw) {
    final m = RegExp(r'LyricContent\s*=\s*"([^"]*)"', caseSensitive: false)
        .firstMatch(raw);
    if (m == null) return raw;
    return m
        .group(1)!
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&');
  }

  static List<LyricLine> _parseKaraoke(String raw) {
    final out = <LyricLine>[];
    for (final line in _karaokeContent(raw).split('\n')) {
      final m = _karaokeLine.firstMatch(line.trim());
      if (m == null) continue;
      final start = int.parse(m.group(1)!);
      final text = decodeEntities(m.group(3)!.replaceAll(_karaokeWord, '')).trim();
      if (text.isNotEmpty) out.add(LyricLine(Duration(milliseconds: start), text));
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  static bool _looksKaraoke(String raw) => _karaokeContent(raw)
      .split('\n')
      .any((l) {
        final m = _karaokeLine.firstMatch(l.trim());
        return m != null && _karaokeWord.hasMatch(m.group(3)!);
      });

  static const _contentKeys = [
    'ttml', 'ttmlContent', 'lyrics', 'lrc', 'content', 'text', 'plainLyrics',
    'syncedLyrics', 'line', 'lines', 'lyric', 'data', 'result', 'response',
  ];

  static String? _unwrap(String raw) {
    var value = raw.replaceAll('\uFEFF', '').trim();
    if (value.startsWith('```')) {
      final rows = value.split('\n').skip(1).toList();
      if (rows.isNotEmpty && rows.last.trim() == '```') rows.removeLast();
      value = rows.join('\n').trim();
    }
    if (value.isEmpty) return null;
    dynamic json;
    try {
      json = jsonDecode(value);
    } catch (_) {
      return value;
    }
    final text = _extract(json)?.trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  static String? _extract(dynamic e) {
    if (e is String) {
      final t = e.trim();
      try {
        final nested = jsonDecode(t);
        if (nested is Map || nested is List) return _extract(nested);
      } catch (_) {}
      return t;
    }
    if (e is List) {
      final joined = e.map(_extract).whereType<String>().join('\n');
      return joined.trim().isEmpty ? null : joined;
    }
    if (e is Map) {
      if (e['isError'] == true || e['ok'] == false) return null;
      final err = e['error'];
      if (err != null && err != false && err != '') return null;
      for (final k in _contentKeys) {
        final v = _extract(e[k]);
        if (v != null) return v;
      }
      final meta = e['metadata'];
      if (meta is Map) {
        final v = _extract(meta);
        if (v != null) return v;
      }
      return _extract(e['words']);
    }
    return null;
  }

  /// Jawaban penyedia mentah (JSON berbungkus, TTML, LRC karaoke, LRC, teks).
  static List<LyricLine>? parseProvider(String raw) {
    var content = _unwrap(raw);
    if (content == null) return null;
    if (content.contains('&lt;tt')) {
      content = content
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .replaceAll('&apos;', "'")
          .replaceAll('&amp;', '&');
    }
    List<LyricLine> lines;
    if (RegExp(r'<tt(?:\s|>)', caseSensitive: false).hasMatch(content) ||
        content.toLowerCase().contains('http://www.w3.org/ns/ttml')) {
      lines = parseTtml(content);
    } else if (_looksKaraoke(content)) {
      lines = _parseKaraoke(content);
    } else if (content.trimLeft().startsWith('<')) {
      lines = const [];
    } else {
      lines = parseLrcText(content);
      if (lines.isEmpty) {
        final bad = RegExp(r'\b(?:lyrics? (?:not found|unavailable)|error)\b',
            caseSensitive: false);
        if (!bad.hasMatch(content)) {
          lines = _plainLines(content
              .split('\n')
              .where((l) => !RegExp(r'^\s*\[[A-Za-z]+:.*\]\s*$').hasMatch(l))
              .join('\n'));
        }
      }
    }
    return lines.any((l) => l.text.trim().isNotEmpty) ? lines : null;
  }

  // ---------------------------------------------------------------- lrc.red

  Future<Lyrics?> lrcRed(String title, String artist, int ms,
      {String? isrc}) async {
    final known = (isrc == null || isrc.isEmpty) ? null : _lrcRedDoc(isrc);
    if (known != null) {
      final l = await _ttmlDoc(known);
      if (l != null) return _wrap(l, 'lrc.red');
    }
    final res = await _json(
        _url('https://lrc.red/search.json', {'q': '$title $artist'.trim()}));
    final raw = (res is Map && res['hits'] is List)
        ? (res['hits'] as List).whereType<Map>()
        : const <Map>[];
    final hits = [
      for (final h in raw)
        _Hit(
          title: _s(h['title']),
          artist: _s(h['artist']),
          duration: (h['duration'] as num?)?.toDouble(),
          isrc: _s(h['isrc']),
        ),
    ];
    final hit = _best(hits, title, artist, ms);
    final found = hit?.isrc == null ? null : _lrcRedDoc(hit!.isrc!);
    if (found == null || found == known) return null;
    final l = await _ttmlDoc(found);
    return l == null ? null : _wrap(l, 'lrc.red');
  }

  // ------------------------------------------------------------- BiniLyrics

  Future<BiniHit?> biniIdentify(String title, String artist, int ms,
      {String? album, String? isrc}) async {
    final q = <String, String>{};
    if (isrc != null && isrc.isNotEmpty) {
      q['isrc'] = isrc;
    } else {
      q['track'] = title;
      q['artist'] = artist;
      if (album != null && album.isNotEmpty) q['album'] = album;
      if (ms ~/ 1000 > 0) q['duration'] = '${ms ~/ 1000}';
    }
    final res = await _json(_url('https://lyrics-api.binimum.org/', q));
    if (res is! Map || res['results'] is! List) return null;
    final hits = [
      for (final h in (res['results'] as List).whereType<Map>())
        _Hit(
          title: _s(h['track_name']),
          artist: _s(h['artist_name']),
          duration: (h['duration'] as num?)?.toDouble(),
          isrc: _s(h['isrc']),
          lyricsUrl: _s(h['lyricsUrl']),
        ),
    ];
    final _Hit? hit = (isrc != null && isrc.isNotEmpty)
        ? (hits.isEmpty ? null : hits.first)
        : _best(hits, title, artist, ms);
    return hit == null ? null : BiniHit(isrc: hit.isrc, lyricsUrl: hit.lyricsUrl);
  }

  Future<Lyrics?> biniLyrics(String title, String artist, int ms,
      {String? album, String? isrc, BiniHit? hit}) async {
    final found = hit ?? await biniIdentify(title, artist, ms, album: album, isrc: isrc);
    final url = found?.lyricsUrl;
    if (url == null || url.isEmpty) return null;
    final l = await _ttmlDoc(url);
    return l == null ? null : _wrap(l, 'BiniLyrics');
  }

  // ----------------------------------------------------------- BetterLyrics

  Future<Lyrics?> betterLyrics(String title, String artist, int ms,
      {String? album, bool portato = false}) async {
    final base = portato
        ? 'https://lyrics-api.boidu.dev/qq/getLyrics'
        : 'https://lyrics-api.boidu.dev/getLyrics';
    final body = await _text(_url(base, {
      's': title,
      'a': artist,
      if (ms ~/ 1000 > 0) 'd': '${ms ~/ 1000}',
      if (album != null && album.isNotEmpty) 'al': album,
    }));
    if (body == null) return null;
    final lines = parseProvider(body);
    return lines == null
        ? null
        : _wrap(lines, portato ? 'BetterLyrics Portato' : 'BetterLyrics');
  }

  // ------------------------------------------------------------- LyricsPlus

  static const _plusMirrors = [
    'https://lyricsplus.prjktla.my.id',
    'https://lyricsplus.atomix.one',
    'https://lyricsplus.binimum.org',
    'https://lyricsplus.prjktla.workers.dev',
    'https://lyricsplus-seven.vercel.app',
    'https://lyrics-plus-backend.vercel.app',
  ];
  String? _plusGood;

  Future<Lyrics?> lyricsPlus(String title, String artist, int ms,
      {String? album, String? isrc}) {
    final hosts = _plusGood == null
        ? _plusMirrors
        : [_plusGood!, ..._plusMirrors.where((m) => m != _plusGood)];
    final done = Completer<Lyrics?>();
    var pending = hosts.length;
    for (final host in hosts) {
      _plusFetch(host, title, artist, ms, album, isrc).then((r) {
        if (done.isCompleted) return;
        if (r != null) {
          _plusGood = host;
          done.complete(r);
        } else if (--pending == 0) {
          done.complete(null);
        }
      }, onError: (_) {
        if (!done.isCompleted && --pending == 0) done.complete(null);
      });
    }
    return done.future;
  }

  Future<Lyrics?> _plusFetch(String host, String title, String artist, int ms,
      String? album, String? isrc) async {
    final j = await _json(_url('$host/v2/lyrics/get', {
      'title': title,
      'artist': artist,
      if (ms ~/ 1000 > 0) 'duration': '${ms ~/ 1000}',
      if (album != null && album.isNotEmpty) 'album': album,
      if (isrc != null && isrc.isNotEmpty) 'isrc': isrc,
    }));
    if (j is! Map || j['lyrics'] is! List) return null;
    final out = <LyricLine>[];
    for (final line in (j['lyrics'] as List).whereType<Map>()) {
      var start = _int(line['time']);
      if (start == null) continue;
      final syl = line['syllabus'] is List
          ? (line['syllabus'] as List).whereType<Map>().toList()
          : <Map>[];
      var text = syl.map((s) => _s(s['text']) ?? '').join();
      if (syl.isNotEmpty) {
        final first = _int(syl.first['time']);
        if (first != null && first < start) start = first;
      }
      text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) text = (_s(line['text']) ?? '').trim();
      if (text.isEmpty) continue;
      out.add(LyricLine(Duration(milliseconds: start), text));
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return _wrap(out, 'LyricsPlus');
  }

  // ----------------------------------------------------------------- Unison

  Future<Lyrics?> unison(String title, String artist, int ms,
      {String? album}) async {
    final res = await _json(_url('https://unison.boidu.dev/lyrics', {
      'song': title,
      'artist': artist,
      if (album != null && album.isNotEmpty) 'album': album,
      if (ms ~/ 1000 > 0) 'duration': '${ms ~/ 1000}',
    }));
    if (res is! Map || res['success'] != true || res['data'] is! Map) {
      return null;
    }
    final data = res['data'] as Map;
    final text = _s(data['lyrics']);
    if (text == null || text.trim().isEmpty) return null;
    final format = (_s(data['format']) ?? '').toLowerCase();
    final sync = (_s(data['syncType']) ?? '').toLowerCase();
    final lines = format == 'ttml'
        ? parseTtml(text)
        : sync == 'plain'
            ? _plainLines(text)
            : parseLrcText(text);
    return _wrap(lines, 'Unison');
  }

  // ---------------------------------------------------------------- YouTube

  Future<Lyrics?> youtubeTranscript(String videoId) async {
    final cues = await _yt.transcript(videoId);
    final lines = [
      for (final c in cues)
        // Keterangan seperti [Musik] atau (Music) bukan lirik.
        if (!RegExp(r'^[\[(].*[\])]$').hasMatch(c.text))
          LyricLine(Duration(milliseconds: c.ms), c.text),
    ];
    return lines.length < 3 ? null : _wrap(lines, 'YouTube captions');
  }

  Future<Lyrics?> youtubeMusic(String videoId) async {
    final tab = await _yt.lyricsTab(videoId);
    if (tab == null) return null;
    if (tab.timed.isNotEmpty) {
      return _wrap([
        for (final c in tab.timed)
          LyricLine(Duration(milliseconds: c.ms), c.text),
      ], 'YouTube Music');
    }
    final plain = tab.plain?.trim() ?? '';
    return plain.isEmpty ? null : Lyrics(plain: plain, source: 'YouTube Music');
  }

  // ----------------------------------------------------------------- KuGou

  static String _stripParen(String s) {
    final t = s.replaceAll(RegExp(r'[(（].*?[)）]'), '').trim();
    return t.isEmpty ? s : t;
  }

  Future<Lyrics?> kugou(String title, String artist, int ms,
      {String? album}) async {
    final keyword = '${_stripParen(title)} - ${_stripParen(artist)}'
        '${(album != null && album.isNotEmpty) ? ' $album' : ''}';
    final seconds = ms ~/ 1000;

    Map? candidate;
    final songs = await _json(_url(
        'https://mobileservice.kugou.com/api/v3/search/song', {
      'version': '9108',
      'plat': '0',
      'pagesize': '8',
      'showtype': '0',
      'keyword': keyword,
    }));
    final info = (songs is Map && songs['data'] is Map && songs['data']['info'] is List)
        ? (songs['data']['info'] as List).whereType<Map>().toList()
        : <Map>[];
    final near = info
        .where((i) =>
            seconds <= 0 ||
            ((_int(i['duration']) ?? -1000) - seconds).abs() <= 8)
        .toList()
      ..sort((a, b) => (((_int(a['duration']) ?? 0) - seconds).abs())
          .compareTo(((_int(b['duration']) ?? 0) - seconds).abs()));
    for (final i in near.take(3)) {
      final hash = _s(i['hash']);
      if (hash == null) continue;
      candidate = await _kugouSearch({'hash': hash});
      if (candidate != null) break;
    }
    candidate ??= await _kugouSearch({
      'keyword': keyword,
      if (seconds > 0) 'duration': '${seconds * 1000}',
    });
    if (candidate == null) return null;

    final res = await _json(_url('https://lyrics.kugou.com/download', {
      'fmt': 'lrc',
      'charset': 'utf8',
      'client': 'pc',
      'ver': '1',
      'id': '${candidate['id']}',
      'accesskey': '${candidate['accesskey']}',
    }));
    if (res is! Map) return null;
    String decoded;
    try {
      decoded = utf8.decode(base64Decode(_s(res['content']) ?? ''),
          allowMalformed: true);
    } catch (_) {
      return null;
    }
    final lines = parseLrcText(_stripCredits(decoded));
    return _wrap(lines, 'KuGou');
  }

  Future<Map?> _kugouSearch(Map<String, String> extra) async {
    final res = await _json(_url('https://lyrics.kugou.com/search', {
      'ver': '1',
      'man': 'yes',
      'client': 'pc',
      ...extra,
    }));
    if (res is! Map || res['candidates'] is! List) return null;
    final list = (res['candidates'] as List).whereType<Map>();
    return list.isEmpty ? null : list.first;
  }

  static final _stamped = RegExp(r'^\[\d{2}:\d{2}\.\d{2,3}\].*$');
  static final _credit = RegExp(r'^.+\][^\[]+[:：].+$');

  static int _stampSeconds(String line) {
    final m = RegExp(r'^\[(\d{2}):(\d{2})').firstMatch(line);
    return m == null ? 999 : int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }

  /// Buang baris kredit (pencipta, penata) di awal dan akhir.
  static String _stripCredits(String raw) {
    final lines = raw
        .replaceAll('\r', '')
        .split('\n')
        .where(_stamped.hasMatch)
        .toList();
    if (lines.isEmpty) return '';
    final headLimit = lines.length - 1 < 30 ? lines.length - 1 : 30;
    var headCut = 0;
    for (var i = headLimit; i >= 0; i--) {
      // Kredit awal selalu di detik-detik pertama; jangan makan lirik asli.
      if (_credit.hasMatch(lines[i]) && _stampSeconds(lines[i]) < 20) {
        headCut = i + 1;
        break;
      }
    }
    final body = lines.sublist(headCut);
    final tailLimit = body.length - 1 < 30 ? body.length - 1 : 30;
    var tailCut = 0;
    for (var i = 0; i <= tailLimit; i++) {
      if (_credit.hasMatch(body[body.length - 1 - i])) {
        tailCut = i + 1;
        break;
      }
    }
    return body.sublist(0, body.length - tailCut).join('\n');
  }

  // ----------------------------------------------------------------- LRCLIB

  Lyrics? _fromLrclib(dynamic j) {
    if (j is! Map || j['instrumental'] == true) return null;
    final synced = j['syncedLyrics'] as String?;
    final plain = j['plainLyrics'] as String?;
    final r = Lyrics(
      synced: synced == null ? const [] : parseLrcText(synced),
      plain: plain ?? '',
      source: 'LRCLIB',
    );
    return r.isEmpty ? null : r;
  }

  Lyrics? _bestFromList(List items, int? seconds) {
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

  Future<T?> _safe<T>(Future<T?> f) async {
    try {
      return await f;
    } catch (_) {
      return null;
    }
  }

  /// LRCLIB: cocok persis, pencarian terstruktur, dan pencarian bebas.
  Future<Lyrics?> lrclib(LyricsQuery q, Song song) async {
    final seconds = song.duration?.inSeconds;
    final results = await Future.wait<Lyrics?>([
      if (q.artist.isNotEmpty)
        _safe((() async {
          final j = await _json(_url('https://lrclib.net/api/get', {
            'track_name': q.title,
            'artist_name': q.artist,
            if (song.album.isNotEmpty) 'album_name': song.album,
            if (seconds != null) 'duration': '$seconds',
          }));
          return _fromLrclib(j);
        })()),
      _safe((() async {
        final list = await _json(_url('https://lrclib.net/api/search', {
          'track_name': q.title,
          if (q.artist.isNotEmpty) 'artist_name': q.artist,
        }));
        return list is List ? _bestFromList(list, seconds) : null;
      })()),
      _safe((() async {
        final list = await _json(_url('https://lrclib.net/api/search',
            {'q': '${q.artist} ${q.title}'.trim()}));
        return list is List ? _bestFromList(list, seconds) : null;
      })()),
    ]);
    for (final r in results) {
      if (r != null && r.synced.isNotEmpty) return r;
    }
    return results.whereType<Lyrics>().firstOrNull;
  }

  // ----------------------------------------------------------------- NetEase

  Future<Lyrics?> netease(LyricsQuery q, Song song) async {
    const headers = {'Referer': 'https://music.163.com/'};
    final res = await _json(
        _url('https://music.163.com/api/search/get/web', {
          'csrf_token': '',
          's': '${q.artist} ${q.title}'.trim(),
          'type': '1',
          'offset': '0',
          'total': 'true',
          'limit': '8',
        }),
        headers: headers);
    final songs = (res is Map && res['result'] is Map)
        ? (res['result'] as Map)['songs']
        : null;
    if (songs is! List) return null;
    final want = norm(q.title);
    final seconds = song.duration?.inSeconds;
    Map? match;
    for (final item in songs.whereType<Map>()) {
      final name = norm('${item['name'] ?? ''}');
      final ms = _int(item['duration']);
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
    final lyric = await _json(
        _url('https://music.163.com/api/song/lyric', {
          'id': '${match['id']}',
          'lv': '1',
          'kv': '1',
          'tv': '-1',
        }),
        headers: headers);
    final text = (lyric is Map && lyric['lrc'] is Map)
        ? _s((lyric['lrc'] as Map)['lyric'])
        : null;
    if (text == null || text.trim().isEmpty) return null;
    final credit = RegExp(r'^(作词|作曲|编曲|制作人|词|曲)\s*[:：]');
    final synced =
        parseLrcText(text).where((l) => !credit.hasMatch(l.text)).toList();
    return synced.length >= 4 ? _wrap(synced, 'NetEase') : null;
  }

  // ------------------------------------------------------ SimpMusic, Megalobiz

  Future<Lyrics?> simpMusic(String videoId, int ms) async {
    if (videoId.isEmpty) return null;
    final res = await _json('https://api-lyrics.simpmusic.org/v1/$videoId');
    if (res is! Map || res['success'] != true || res['data'] is! List) {
      return null;
    }
    final seconds = ms ~/ 1000;
    Map? track;
    var best = double.infinity;
    for (final t in (res['data'] as List).whereType<Map>()) {
      final d = ((_int(t['duration']) ?? 0) - seconds).abs().toDouble();
      if (seconds > 0 && d > 10) continue;
      if (d < best) {
        track = t;
        best = d;
      }
    }
    if (track == null) return null;
    final rich = _s(track['richSyncLyrics']) ?? '';
    final synced = _s(track['syncedLyrics']) ?? '';
    final lines = rich.trim().isNotEmpty && parseLrcText(rich).isNotEmpty
        ? parseLrcText(rich)
        : parseLrcText(synced);
    return _wrap(lines, 'SimpMusic');
  }

  Future<Lyrics?> megalobiz(String title, String artist) async {
    const base = 'https://www.megalobiz.com';
    final results = await _text(
        _url('$base/searchall', {'qry': '$artist $title'.trim()}),
        headers: _browser);
    if (results == null) return null;
    final path = RegExp(r'''href=["'](/lrc/maker/download/[^"']+)["']''',
            caseSensitive: false)
        .firstMatch(results)
        ?.group(1);
    if (path == null) return null;
    final page = await _text(base + path.replaceAll('&amp;', '&'),
        headers: _browser);
    if (page == null) return null;
    final raw = RegExp(r'''id=["']lrc_[^"']*_details["'][^>]*>(.*?)</span>''',
            caseSensitive: false, dotAll: true)
        .firstMatch(page)
        ?.group(1);
    if (raw == null) return null;
    final lrc = decodeEntities(raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), ''));
    return _wrap(parseLrcText(lrc), 'Megalobiz');
  }

  // ------------------------------------------------------ HTML -> teks biasa

  static String _htmlToText(String html) => decodeEntities(html
          .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'</(p|div|li)>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'<[^>]+>'), ''))
      .replaceAll('\r', '');

  static final _divTag = RegExp(r'<(/?)div\b[^>]*>', caseSensitive: false);

  /// Isi <div> yang tag pembukanya memuat [marker], sampai penutupnya.
  static List<String> _divBlocks(String html, String marker) {
    final out = <String>[];
    var from = 0;
    while (true) {
      final at = html.indexOf(marker, from);
      if (at < 0) break;
      final open = html.indexOf('>', at);
      if (open < 0) break;
      var depth = 1;
      var closed = false;
      for (final m in _divTag.allMatches(html.substring(open + 1))) {
        depth += m.group(1) == '/' ? -1 : 1;
        if (depth == 0) {
          out.add(html.substring(open + 1, open + 1 + m.start));
          from = open + 1 + m.end;
          closed = true;
          break;
        }
      }
      if (!closed) break;
    }
    return out;
  }

  /// Hapus seluruh <div> yang tag pembukanya memuat [marker].
  static String _removeDivs(String html, String marker) {
    var s = html;
    var from = 0;
    while (true) {
      final at = s.indexOf(marker, from);
      if (at < 0) return s;
      final start = s.lastIndexOf('<', at);
      final open = s.indexOf('>', at);
      if (start < 0 || open < 0) return s;
      var depth = 1;
      var end = -1;
      for (final m in _divTag.allMatches(s.substring(open + 1))) {
        depth += m.group(1) == '/' ? -1 : 1;
        if (depth == 0) {
          end = open + 1 + m.end;
          break;
        }
      }
      if (end < 0) return s;
      s = s.substring(0, start) + s.substring(end);
      from = start;
    }
  }

  static String _tidy(String text) {
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        // Penanda bagian seperti [Verse 1] / [Chorus] tidak ikut ditampilkan.
        .where((l) => !RegExp(r'^\[[^\]]{1,40}\]$').hasMatch(l))
        .toList();
    return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  // ------------------------------------------------------------------ Genius

  static final _geniusNoise = RegExp(
      r'\s*[(\[]\s*(?:from|feat\.?|ft\.?|featuring|with|prod\.?|produced by|official|lyrical|video|audio|remix|music video|visualizer|mv|hd|4k|hq|full song)[^)\]]*[)\]]'
      r'|\s*\b(?:official\s+(?:music\s+)?(?:video|audio)|lyrical(?:\s+video)?|full\s+song|4k\s+video|hd\s+video|music\s+video)\b',
      caseSensitive: false);

  static String _geniusClean(String s) {
    final t = s
        .replaceAll(RegExp(r'[♪♫★☆【】《》「」~_]'), ' ')
        .replaceAll(_geniusNoise, ' ')
        .replaceAll(
            RegExp(r'\b(?:prod(?:uced)?\.?(?:\s+by)?)\s+.*$',
                caseSensitive: false),
            ' ')
        .split(' | ')
        .first
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return t.isEmpty ? s.trim() : t;
  }

  Future<Lyrics?> genius(String title, String artist) async {
    final cleanTitle = _geniusClean(title);
    final cleanArtist = _geniusClean(artist);

    bool same(String a, String b) =>
        a.trim().toLowerCase() == b.trim().toLowerCase();
    var exTitle = cleanTitle;
    var exArtist = cleanArtist;
    final sep = RegExp(r'\s*[-–—:]\s*').firstMatch(cleanTitle);
    if (sep != null) {
      final a = cleanTitle.substring(0, sep.start).trim();
      final b = cleanTitle.substring(sep.end).trim();
      if (same(a, cleanArtist)) {
        exTitle = b;
      } else if (same(b, cleanArtist)) {
        exTitle = a;
      } else if (a.isNotEmpty && b.isNotEmpty) {
        exTitle = b;
        if (cleanArtist.isEmpty) exArtist = a;
      }
    }
    final noBrackets = exTitle
        .replaceAll(RegExp(r'\s*[(\[].*?[)\]]'), ' ')
        .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final attempts = <(String, String, String)>[];
    if (exArtist.isNotEmpty && exTitle.isNotEmpty) {
      attempts.add(('$exArtist $exTitle'.trim(), exTitle, exArtist));
    }
    if (exArtist.isNotEmpty && noBrackets.isNotEmpty && noBrackets != exTitle) {
      attempts.add(('$exArtist $noBrackets'.trim(), noBrackets, exArtist));
    }
    if (cleanTitle != exTitle) {
      attempts.add(('$cleanArtist $cleanTitle'.trim(), cleanTitle, cleanArtist));
      attempts.add((cleanTitle, exTitle, exArtist));
    }
    if (noBrackets.isNotEmpty) {
      attempts.add((noBrackets, noBrackets, exArtist));
    } else if (exTitle.isNotEmpty) {
      attempts.add((exTitle, exTitle, exArtist));
    }

    final seen = <String>{};
    String? songUrl;
    for (final (query, t, a) in attempts) {
      if (!seen.add(query)) continue;
      songUrl = await _geniusSearch(query, t, a);
      if (songUrl != null) break;
    }
    if (songUrl == null) return null;

    final page = await _text(songUrl, headers: _browser, seconds: 9);
    if (page == null) return null;
    var blocks = _divBlocks(page, 'data-lyrics-container="true"');
    if (blocks.isEmpty) blocks = _divBlocks(page, 'class="lyrics"');
    if (blocks.isEmpty) return null;

    final buffer = StringBuffer();
    for (var block in blocks) {
      for (final marker in const [
        'data-exclude-from-selection="true"',
        'LyricsHeader__Container',
        'SongBioPreview__Container',
        'InreadAd__Container',
      ]) {
        block = _removeDivs(block, marker);
      }
      block = block
          .replaceAll(
              RegExp(r'<(script|style|button)\b[^>]*>.*?</\1>',
                  caseSensitive: false, dotAll: true),
              '');
      final text = _htmlToText(block);
      if (text.trim().isNotEmpty) buffer.writeln(text);
    }
    final cleaned = buffer
        .toString()
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u200B', ' ')
        .replaceAll('\uFEFF', ' ')
        .replaceAll(RegExp(r'\d*You might also like', caseSensitive: false), '')
        .replaceAll(RegExp(r'\d*Embed\s*$', caseSensitive: false), '');
    final text = _tidy(cleaned);
    return text.length < 40 ? null : Lyrics(plain: text, source: 'Genius');
  }

  Future<String?> _geniusSearch(String query, String title, String artist) async {
    final res = await _json(
        'https://genius.com/api/search/multi?q=${Uri.encodeQueryComponent(query)}',
        headers: _browser);
    final sections = (res is Map && res['response'] is Map)
        ? (res['response'] as Map)['sections']
        : null;
    if (sections is! List) return null;
    Map? songSection;
    for (final s in sections.whereType<Map>()) {
      if (s['type'] == 'song') {
        songSection = s;
        break;
      }
    }
    final hits = songSection?['hits'];
    if (hits is! List) return null;

    final wantTitle = title.toLowerCase();
    final wantArtist = artist.toLowerCase();
    String? best;
    var bestScore = 0;
    for (final hit in hits.whereType<Map>()) {
      final r = hit['result'];
      if (r is! Map) continue;
      final t = (_s(r['title']) ?? '').toLowerCase();
      final a = (_s(r['artist_names']) ?? '').toLowerCase();
      final titleOk = wantTitle.isNotEmpty &&
          (t == wantTitle || t.contains(wantTitle) || wantTitle.contains(t));
      final artistOk = wantArtist.isNotEmpty &&
          (a == wantArtist || a.contains(wantArtist) || wantArtist.contains(a));
      if (!titleOk && !artistOk) continue;
      var score = 0;
      if (t == wantTitle) {
        score += 50;
      } else if (titleOk) {
        score += 25;
      }
      if (artistOk) score += a == wantArtist ? 40 : 20;
      final path = (_s(r['path']) ?? '').toLowerCase();
      if (path.contains('translation') && !wantTitle.contains('translation')) {
        score -= 30;
      }
      if (path.contains('türkçe') || path.contains('polskie-tlumaczenie')) {
        score -= 40;
      }
      if (path.contains('tracklist') || path.contains('album-art')) score -= 50;
      if (score > bestScore) {
        bestScore = score;
        best = _s(r['url']);
      }
    }
    return best;
  }

  // -------------------------------------------------------------- lyrics.ovh

  Future<Lyrics?> ovh(LyricsQuery q) async {
    if (q.artist.isEmpty) return null;
    final res = await _json(Uri(
      scheme: 'https',
      host: 'api.lyrics.ovh',
      pathSegments: ['v1', q.artist, q.title],
    ).toString());
    final text = res is Map ? _s(res['lyrics']) : null;
    if (text == null || text.trim().isEmpty) return null;
    return Lyrics(plain: text.trim(), source: 'lyrics.ovh');
  }

  // --------------------------------------------------------------- Chordtela

  static final _chordToken =
      RegExp(r'^[A-G][#b]?(m|maj|min|dim|aug|sus|add)?\d*(/[A-G][#b]?)?$');

  static bool _isChordLine(String line) {
    final tokens =
        line.trim().split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    if (tokens.isEmpty) return false;
    return tokens.every((t) => _chordToken.hasMatch(t) || t == '|' || t == 'x');
  }

  Future<Lyrics?> chordtela(LyricsQuery q) async {
    if (q.artist.isEmpty) return null;
    final search = await _text(
        _url('https://www.chordtela.com/',
            {'s': '${q.artist} ${q.title}'.trim()}),
        headers: _browser,
        seconds: 9);
    if (search == null) return null;
    final want = norm(q.title);
    final who = norm(q.artist);
    String? link;
    for (final m in RegExp(
            r'<a[^>]+href="(https?://(?:www\.)?chordtela\.com/[^"#?]+)"[^>]*>(.*?)</a>',
            caseSensitive: false,
            dotAll: true)
        .allMatches(search)) {
      final label = norm(_htmlToText(m.group(2)!));
      if (label.contains(want) && label.contains(who)) {
        link = m.group(1);
        break;
      }
    }
    if (link == null) return null;
    final page = await _text(link, headers: _browser, seconds: 9);
    if (page == null) return null;
    final pre = RegExp(r'<pre[^>]*>(.*?)</pre>',
            caseSensitive: false, dotAll: true)
        .allMatches(page)
        .map((m) => _htmlToText(m.group(1)!))
        .join('\n');
    if (pre.trim().isEmpty) return null;
    final words = pre.split('\n').where((l) => !_isChordLine(l)).join('\n');
    final text = _tidy(words);
    return text.length < 40 ? null : Lyrics(plain: text, source: 'Chordtela');
  }
}
