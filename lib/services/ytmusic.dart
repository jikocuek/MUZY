import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/song.dart';

/// Satu baris berwaktu (milidetik) dari lirik atau transkrip YouTube.
class TimedCue {
  const TimedCue(this.ms, this.text);
  final int ms;
  final String text;
}

/// Isi tab Lirik YouTube Music: baris berwaktu bila ada, atau teks biasa.
class TabLyrics {
  const TabLyrics(this.timed, this.plain);
  final List<TimedCue> timed;
  final String? plain;
}

class SearchPage {
  const SearchPage(this.songs, this.next);
  final List<Song> songs;
  final String? next;
}

/// Scraper InnerTube YouTube Music (API internal music.youtube.com).
class YtMusic {
  YtMusic({http.Client? client}) : _http = client ?? http.Client();

  final http.Client _http;

  static const _songsFilter = 'EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D';
  static const _videosFilter = 'EgWKAQIQAWoKEAkQChAFEAMQBA%3D%3D';

  String get _clientVersion {
    final d = DateTime.now().toUtc().subtract(const Duration(days: 1));
    String two(int v) => v.toString().padLeft(2, '0');
    return '1.${d.year}${two(d.month)}${two(d.day)}.01.00';
  }

  Future<Map<String, dynamic>> _post(String endpoint, Map<String, dynamic> body,
      {String query = ''}) async {
    final res = await _http
        .post(
          Uri.parse(
              'https://music.youtube.com/youtubei/v1/$endpoint?prettyPrint=false$query'),
          headers: const {
            'Content-Type': 'application/json',
            'Origin': 'https://music.youtube.com',
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36',
          },
          body: jsonEncode({
            'context': {
              'client': {
                'clientName': 'WEB_REMIX',
                'clientVersion': _clientVersion,
                'hl': 'id',
                'gl': 'ID',
              },
            },
            ...body,
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('YouTube Music menjawab ${res.statusCode}');
    }
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  /// Klien Android Music: satu-satunya yang diberi lirik berwaktu oleh
  /// YouTube Music (klien web hanya mendapat teks biasa).
  Future<Map<String, dynamic>> _postMobile(
      String endpoint, Map<String, dynamic> body) async {
    const version = '7.21.50';
    final res = await _http
        .post(
          Uri.parse(
              'https://music.youtube.com/youtubei/v1/$endpoint?prettyPrint=false&hl=id'),
          headers: const {
            'Content-Type': 'application/json',
            'Origin': 'https://music.youtube.com',
            'X-Origin': 'https://music.youtube.com',
            'Referer': 'https://music.youtube.com/',
            'X-YouTube-Client-Name': '21',
            'X-YouTube-Client-Version': version,
            'User-Agent':
                'com.google.android.apps.youtube.music/$version (Linux; U; Android 14) gzip',
          },
          body: jsonEncode({
            'context': {
              'client': {
                'clientName': 'ANDROID_MUSIC',
                'clientVersion': version,
                'hl': 'id',
                'gl': 'ID',
              },
              'user': {'lockedSafetyMode': false},
              'request': {'useSsl': true},
            },
            ...body,
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw Exception('YouTube Music menjawab ${res.statusCode}');
    }
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  /// Lirik dari tab "Lirik": berwaktu (klien mobile) atau teks biasa.
  Future<TabLyrics?> lyricsTab(String videoId) async {
    final next = await _post('next', {'videoId': videoId, 'isAudioOnly': true});
    Map? endpoint;
    for (final tab in _findAll(next, 'tabRenderer')) {
      final id = tab['endpoint']?['browseEndpoint']?['browseId'];
      final labels = _strings(tab).map((e) => e.toLowerCase());
      final isLyrics = (id is String && id.startsWith('MPLY')) ||
          labels.contains('lyrics') ||
          labels.contains('lirik');
      if (!isLyrics) continue;
      for (final e in _findAll(tab, 'browseEndpoint')) {
        endpoint = e;
        break;
      }
      if (endpoint != null) break;
    }
    if (endpoint == null) return null;
    final browseId = endpoint['browseId'];
    if (browseId is! String) return null;
    final params = endpoint['params'];
    final body = <String, dynamic>{
      'browseId': browseId,
      if (params is String) 'params': params,
    };

    Map<String, dynamic>? page;
    try {
      page = await _postMobile('browse', body);
    } catch (_) {}
    final timed = page == null ? <TimedCue>[] : _timedCues(page);
    var plain = page == null ? null : _plainOf(page);
    if (timed.isEmpty && plain == null) {
      try {
        plain = _plainOf(await _post('browse', body));
      } catch (_) {}
    }
    if (timed.isEmpty && plain == null) return null;
    return TabLyrics(timed, plain);
  }

  static List<TimedCue> _timedCues(Object? page) {
    final out = <TimedCue>[];
    final data = _findList(page, 'timedLyricsData');
    if (data == null) return out;
    for (final item in data.whereType<Map>()) {
      final text = (item['lyricLine'] as String? ?? '').trim();
      final cue = item['cueRange'];
      final start = cue is Map
          ? int.tryParse('${cue['startTimeMilliseconds']}')
          : null;
      if (text.isEmpty || start == null) continue;
      out.add(TimedCue(start, text));
    }
    out.sort((a, b) => a.ms.compareTo(b.ms));
    return out;
  }

  static String? _plainOf(Object? page) {
    for (final shelf in _findAll(page, 'musicDescriptionShelfRenderer')) {
      final text = _strings(shelf['description']).join().trim();
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  /// Transkrip berwaktu video (dipakai sebagai sumber lirik terakhir).
  Future<List<TimedCue>> transcript(String videoId) async {
    final bytes = <int>[10, videoId.length, ...videoId.codeUnits];
    final json = await _post('get_transcript', {'params': base64Encode(bytes)});
    final out = <TimedCue>[];
    for (final cue in _findAll(json, 'transcriptCueRenderer')) {
      final start = int.tryParse('${cue['startOffsetMs']}');
      if (start == null) continue;
      final text = _strings(cue['cue'])
          .join()
          .replaceAll(RegExp(r'^[ \n♪]+|[ \n♪]+$'), '');
      if (text.isNotEmpty) out.add(TimedCue(start, text));
    }
    out.sort((a, b) => a.ms.compareTo(b.ms));
    return out;
  }

  static List<String> _strings(Object? e) {
    if (e is String) return [e];
    if (e is List) return [for (final x in e) ..._strings(x)];
    if (e is Map) {
      final direct = e['text'] ?? e['simpleText'];
      if (direct is String) return [direct];
      return [for (final v in e.values) ..._strings(v)];
    }
    return const [];
  }

  static List? _findList(Object? node, String key) {
    if (node is Map) {
      final here = node[key];
      if (here is List) return here;
      for (final v in node.values) {
        final found = _findList(v, key);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final v in node) {
        final found = _findList(v, key);
        if (found != null) return found;
      }
    }
    return null;
  }

  Future<List<Song>> search(String query) async =>
      (await searchPage(query)).songs;

  /// Satu halaman hasil pencarian beserta token halaman berikutnya.
  Future<SearchPage> searchPage(String query, {bool videos = false}) async {
    final json = await _post('search',
        {'query': query, 'params': videos ? _videosFilter : _songsFilter});
    return SearchPage(parseSongs(json), continuationOf(json));
  }

  /// Halaman lanjutan dari token yang dikembalikan [searchPage].
  Future<SearchPage> searchMore(String token) async {
    final json = await _post('search', const {},
        query: '&ctoken=$token&continuation=$token');
    return SearchPage(parseSongs(json), continuationOf(json));
  }

  /// Lirik teks dari tab "Lirik" YouTube Music (tanpa waktu).
  Future<String?> lyrics(String videoId) async {
    final next = await _post('next', {'videoId': videoId, 'isAudioOnly': true});
    String? browseId;
    for (final tab in _findAll(next, 'tabRenderer')) {
      final id = tab['endpoint']?['browseEndpoint']?['browseId'];
      if (id is String && id.startsWith('MPLY')) {
        browseId = id;
        break;
      }
    }
    if (browseId == null) return null;
    final res = await _post('browse', {'browseId': browseId});
    for (final shelf in _findAll(res, 'musicDescriptionShelfRenderer')) {
      final text = _runs(shelf['description']).map((e) => e['text']).join();
      if (text.trim().isNotEmpty) return text.trim();
    }
    return null;
  }

  /// Token halaman berikutnya dari respons pencarian, bila ada.
  static String? continuationOf(Object? json) {
    for (final m in _findAll(json, 'nextContinuationData')) {
      final t = m['continuation'];
      if (t is String && t.isNotEmpty) return t;
    }
    for (final m in _findAll(json, 'continuationCommand')) {
      final t = m['token'];
      if (t is String && t.isNotEmpty) return t;
    }
    return null;
  }

  /// Antrean otomatis (radio) dari sebuah lagu.
  Future<List<Song>> radio(String videoId) async {
    final json = await _post('next', {
      'videoId': videoId,
      'playlistId': 'RDAMVM$videoId',
      'isAudioOnly': true,
    });
    return parseSongs(json);
  }

  Future<List<String>> suggestions(String input) async {
    final json =
        await _post('music/get_search_suggestions', {'input': input});
    final out = <String>[];
    for (final r in _findAll(json, 'searchSuggestionRenderer')) {
      final text = _runs(r['suggestion']).map((e) => e['text']).join();
      if (text.isNotEmpty) out.add(text);
    }
    return out;
  }

  static List<Song> parseSongs(Object? json) {
    final seen = <String>{};
    final out = <Song>[];
    void add(Song? s) {
      if (s != null && seen.add(s.id)) out.add(s);
    }

    for (final r in _findAll(json, 'musicResponsiveListItemRenderer')) {
      add(_fromListItem(r));
    }
    for (final r in _findAll(json, 'playlistPanelVideoRenderer')) {
      add(_fromPanel(r));
    }
    return out;
  }

  static Song? _fromListItem(Map r) {
    final columns = (r['flexColumns'] as List?) ?? const [];
    if (columns.isEmpty) return null;
    List<Map> runsAt(int i) => _runs((columns[i] as Map?)?[
        'musicResponsiveListItemFlexColumnRenderer']?['text']);

    final titleRuns = runsAt(0);
    if (titleRuns.isEmpty) return null;
    final id = (r['playlistItemData']?['videoId'] ??
            titleRuns.first['navigationEndpoint']?['watchEndpoint']
                ?['videoId'])
        as String?;
    if (id == null) return null;

    final details = <Map>[
      for (var i = 1; i < columns.length; i++) ...runsAt(i),
    ];
    final fixed = (r['fixedColumns'] as List?) ?? const [];
    final fixedRuns = fixed.isEmpty
        ? const <Map>[]
        : _runs((fixed.first as Map)[
            'musicResponsiveListItemFixedColumnRenderer']?['text']);

    return _build(
      id: id,
      title: titleRuns.map((e) => e['text']).join(),
      details: [...details, ...fixedRuns],
      thumbnails: r['thumbnail']?['musicThumbnailRenderer']?['thumbnail']
          ?['thumbnails'] as List?,
    );
  }

  static Song? _fromPanel(Map r) {
    final id = r['videoId'] as String?;
    final title = _runs(r['title']).map((e) => e['text']).join();
    if (id == null || title.isEmpty) return null;
    return _build(
      id: id,
      title: title,
      details: [..._runs(r['longBylineText']), ..._runs(r['lengthText'])],
      thumbnails: r['thumbnail']?['thumbnails'] as List?,
    );
  }

  static Song _build({
    required String id,
    required String title,
    required List<Map> details,
    required List? thumbnails,
  }) {
    final artists = <String>[];
    var album = '';
    Duration? duration;
    final plain = <String>[];

    for (final run in details) {
      final text = (run['text'] as String? ?? '').trim();
      if (text.isEmpty || text == '•') continue;
      final browseId = run['navigationEndpoint']?['browseEndpoint']
          ?['browseId'] as String?;
      if (RegExp(r'^(\d+:)?\d{1,2}:\d{2}$').hasMatch(text)) {
        duration = _parseDuration(text);
      } else if (browseId != null && browseId.startsWith('UC')) {
        artists.add(text);
      } else if (browseId != null && browseId.startsWith('MPRE')) {
        album = text;
      } else if (text != '&' && text != ',') {
        plain.add(text);
      }
    }
    if (artists.isEmpty) {
      const labels = {'Lagu', 'Song', 'Video'};
      final guess = plain.where((t) => !labels.contains(t));
      if (guess.isNotEmpty) artists.add(guess.first);
    }

    return Song(
      id: id,
      title: title,
      artist: artists.isEmpty ? 'Tidak diketahui' : artists.join(', '),
      album: album,
      duration: duration,
      thumbnail: (thumbnails == null || thumbnails.isEmpty)
          ? 'https://i.ytimg.com/vi/$id/hqdefault.jpg'
          : thumbnails.last['url'] as String,
    );
  }

  static Duration _parseDuration(String s) {
    var total = 0;
    for (final part in s.split(':')) {
      total = total * 60 + int.parse(part);
    }
    return Duration(seconds: total);
  }

  static List<Map> _runs(Object? text) {
    if (text is Map && text['runs'] is List) {
      return (text['runs'] as List).whereType<Map>().toList();
    }
    return const [];
  }

  static Iterable<Map> _findAll(Object? node, String key) sync* {
    if (node is Map) {
      for (final e in node.entries) {
        if (e.key == key && e.value is Map) {
          yield e.value as Map;
        } else {
          yield* _findAll(e.value, key);
        }
      }
    } else if (node is List) {
      for (final item in node) {
        yield* _findAll(item, key);
      }
    }
  }
}
