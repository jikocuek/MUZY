import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/song.dart';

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
