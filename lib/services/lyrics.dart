import '../models/song.dart';
import 'lyric_models.dart';
import 'lyric_providers.dart';
import 'ytmusic.dart';

export 'lyric_models.dart';

/// Pencari lirik. Semua sumber ditanya bersamaan, lalu dipilih menurut
/// urutan prioritas (urutan sama dengan BitChord): lirik tersinkron pertama
/// menang; bila tak ada, teks biasa pertama.
///
/// Urutan: lrc.red, BiniLyrics, BetterLyrics, BetterLyrics Portato,
/// LyricsPlus, Unison, YouTube captions, YouTube Music, KuGou, LRCLIB,
/// NetEase, SimpMusic, Megalobiz. Teks biasa sebagai cadangan terakhir:
/// Genius, lyrics.ovh, Chordtela.
class LyricsService {
  LyricsService(YtMusic yt) : _p = LyricProviders(yt);

  final LyricProviders _p;
  final _cache = <String, Lyrics>{};
  final _inflight = <String, Future<Lyrics>>{};
  final _isrcs = <String, String>{};

  // ---------------------------------------------------------------- parsing

  static List<LyricLine> parseLrc(String lrc) => parseLrcText(lrc);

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
        .replaceAll(RegExp(r'\s+-\s+Topic$'), '')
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
        final split = LyricsQuery(right, left.isEmpty ? first : left);
        out.add(split);
        out.add(LyricsQuery(right, first));
        // "Artis - Judul" dengan artis yang sama dengan kanal: pecahan itu
        // hampir pasti benar, jadi dicoba lebih dulu.
        if (first.isNotEmpty &&
            LyricProviders.norm(left) == LyricProviders.norm(first)) {
          out.insert(0, out.removeAt(1));
        }
      }
    }
    if (artists.length > 1) out.add(LyricsQuery(title, artists[1]));
    out.add(LyricsQuery(title, ''));
    final seen = <String>{};
    return out.where((q) => seen.add('${q.title}|${q.artist}')).toList();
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

  /// Satu sumber: tak pernah melempar, dan dibatasi waktu.
  Future<Lyrics?> _guard(Future<Lyrics?> f, {int seconds = 8}) async {
    try {
      return await f.timeout(Duration(seconds: seconds));
    } catch (_) {
      return null;
    }
  }

  /// Menunggu sumber menurut urutan prioritas (semuanya sudah berjalan).
  Future<Lyrics?> _pick(List<Future<Lyrics?>> racing) async {
    Lyrics? plain;
    for (final f in racing) {
      final found = await f;
      if (found == null) continue;
      if (found.synced.isNotEmpty) return found;
      plain ??= found;
    }
    return plain;
  }

  Future<Lyrics> _run(Song song) async {
    final qs = queries(song);
    final q = qs.first;
    final ms = song.duration?.inMilliseconds ?? 0;
    final album = song.album;

    // BiniLyrics mengenali rekaman lewat judul; ISRC-nya dipakai sumber lain.
    var isrc = _isrcs[song.id];
    BiniHit? hit;
    if (isrc == null) {
      hit = await _guard2(_p.biniIdentify(q.title, q.artist, ms, album: album));
      final found = hit?.isrc;
      if (found != null && found.isNotEmpty) {
        isrc = found;
        _remember(song.id, found);
      }
    }

    final racing = <Future<Lyrics?>>[
      _guard(_p.lrcRed(q.title, q.artist, ms, isrc: isrc)),
      _guard(_p.biniLyrics(q.title, q.artist, ms,
          album: album, isrc: isrc, hit: hit)),
      _guard(_p.betterLyrics(q.title, q.artist, ms, album: album)),
      _guard(_p.betterLyrics(q.title, q.artist, ms,
          album: album, portato: true)),
      _guard(_p.lyricsPlus(q.title, q.artist, ms, album: album, isrc: isrc)),
      _guard(_p.unison(q.title, q.artist, ms, album: album)),
      _guard(_p.youtubeTranscript(song.id), seconds: 10),
      _guard(_p.youtubeMusic(song.id), seconds: 12),
      _guard(_p.kugou(q.title, q.artist, ms, album: album)),
      _guard(_p.lrclib(q, song)),
      _guard(_p.netease(q, song)),
      _guard(_p.simpMusic(song.id, ms)),
      _guard(_p.megalobiz(q.title, q.artist)),
    ];

    Lyrics? best = await _pick(racing);
    if (best != null && best.synced.isNotEmpty) return _keep(song, best);

    // Judul YouTube sering "Artis - Judul": coba variasi lain di sumber
    // yang mencari berdasarkan nama.
    for (var i = 1; i < qs.length && i < 4; i++) {
      final a = qs[i];
      final r = await _pick([
        _guard(_p.lrcRed(a.title, a.artist, ms)),
        _guard(_p.betterLyrics(a.title, a.artist, ms, album: album)),
        _guard(_p.unison(a.title, a.artist, ms, album: album)),
        _guard(_p.kugou(a.title, a.artist, ms, album: album)),
        _guard(_p.lrclib(a, song)),
        _guard(_p.netease(a, song)),
      ]);
      if (r == null) continue;
      if (r.synced.isNotEmpty) return _keep(song, r);
      best ??= r;
    }

    // Teks biasa, hanya bila belum ada sama sekali.
    if (best == null) {
      for (final a in qs.take(2)) {
        best = await _guard(_p.genius(a.title, a.artist), seconds: 14);
        if (best != null) break;
      }
    }
    if (best == null) {
      for (final a in qs.take(3)) {
        best = await _guard(_p.ovh(a));
        if (best != null) break;
      }
    }
    if (best == null) {
      for (final a in qs.take(3)) {
        best = await _guard(_p.chordtela(a), seconds: 14);
        if (best != null) break;
      }
    }
    return best == null ? const Lyrics() : _keep(song, best);
  }

  Future<BiniHit?> _guard2(Future<BiniHit?> f) async {
    try {
      return await f.timeout(const Duration(milliseconds: 2500));
    } catch (_) {
      return null;
    }
  }

  void _remember(String id, String isrc) {
    if (_isrcs.length >= 100) _isrcs.remove(_isrcs.keys.first);
    _isrcs[id] = isrc;
  }

  Lyrics _keep(Song song, Lyrics value) {
    if (_cache.length >= 80) _cache.remove(_cache.keys.first);
    return _cache[song.id] = value;
  }
}
