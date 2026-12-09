// ignore_for_file: experimental_member_use
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class _Resolved {
  _Resolved(this.url, this.userAgent, this.length, this.mime);
  final Uri url;
  final String? userAgent;
  final int length;
  final String mime;
  final DateTime at = DateTime.now();
  bool get fresh => DateTime.now().difference(at) < const Duration(hours: 3);
}

/// Mencari URL audio. Beberapa jalur dicoba berurutan karena YouTube
/// sering memblokir salah satunya.
class StreamResolver {
  StreamResolver._();
  static final instance = StreamResolver._();

  final _http = http.Client();
  final _yt = YoutubeExplode();
  final _cache = <String, _Resolved>{};

  static const _visionUa =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15';

  void forget(String id) => _cache.remove(id);

  Future<_Resolved> resolve(String id) async {
    final hit = _cache[id];
    if (hit != null && hit.fresh) return hit;

    final attempts = <Future<_Resolved?> Function()>[
      () => _vision(id),
      () => _explode(id, YoutubeApiClient.androidVr),
      () => _explode(id, YoutubeApiClient.ios),
      () => _explode(id, null),
    ];
    Object? lastError;
    for (final attempt in attempts) {
      try {
        final r = await attempt().timeout(const Duration(seconds: 15));
        if (r != null && await _works(r)) return _cache[id] = r;
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception('Audio tidak bisa diambil. ${lastError ?? ''}');
  }

  Future<bool> _works(_Resolved r) async {
    final req = http.Request('GET', r.url)
      ..headers['Range'] = 'bytes=0-1';
    if (r.userAgent != null) req.headers['User-Agent'] = r.userAgent!;
    final res = await _http.send(req).timeout(const Duration(seconds: 10));
    await res.stream.drain<void>();
    return res.statusCode == 200 || res.statusCode == 206;
  }

  Future<_Resolved?> _vision(String id) async {
    const client = {
      'clientName': 'VISIONOS',
      'clientVersion': '1.02',
      'deviceMake': 'Apple',
      'deviceModel': 'RealityDevice17,1',
      'osName': 'visionOS',
      'osVersion': '26.5.23O471',
      'userAgent': _visionUa,
      'hl': 'en',
    };
    final headers = {
      'Content-Type': 'application/json',
      'User-Agent': _visionUa,
      'X-YouTube-Client-Name': '101',
      'X-YouTube-Client-Version': '1.02',
    };
    final visitorRes = await _http.post(
      Uri.parse(
          'https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false'),
      headers: headers,
      body: jsonEncode({
        'context': {'client': client}
      }),
    );
    final visitor = (jsonDecode(visitorRes.body)
        as Map)['responseContext']?['visitorData'] as String?;

    final res = await _http.post(
      Uri.parse(
          'https://youtubei.googleapis.com/youtubei/v1/player?prettyPrint=false'),
      headers: {
        ...headers,
        if (visitor != null) 'X-Goog-Visitor-Id': visitor,
      },
      body: jsonEncode({
        'context': {
          'client': {
            ...client,
            if (visitor != null) 'visitorData': visitor,
          }
        },
        'videoId': id,
        'contentCheckOk': true,
        'racyCheckOk': true,
      }),
    );
    final json = jsonDecode(res.body) as Map;
    final formats = (json['streamingData']?['adaptiveFormats'] as List?)
            ?.whereType<Map>()
            .where((f) =>
                f['url'] != null &&
                f['contentLength'] != null &&
                (f['mimeType'] as String).startsWith('audio/mp4'))
            .toList() ??
        [];
    if (formats.isEmpty) return null;
    formats.sort((a, b) => (b['bitrate'] as num).compareTo(a['bitrate'] as num));
    final best = formats.first;
    return _Resolved(
      Uri.parse(best['url'] as String),
      _visionUa,
      int.parse(best['contentLength'] as String),
      'audio/mp4',
    );
  }

  Future<_Resolved?> _explode(String id, YoutubeApiClient? client) async {
    final manifest = await _yt.videos.streamsClient.getManifest(
      id,
      ytClients: client == null ? null : [client],
    );
    final audio = manifest.audioOnly.toList();
    if (audio.isEmpty) return null;
    final mp4 = audio.where((s) => s.container.name == 'mp4').toList();
    final pool = mp4.isNotEmpty ? mp4 : audio;
    pool.sort((a, b) =>
        b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond));
    final best = pool.first;
    final context = client?.payload['context'];
    final ua = (context is Map) ? (context['client']?['userAgent']) : null;
    return _Resolved(
      best.url,
      ua as String?,
      best.size.totalBytes,
      best.container.name == 'mp4' ? 'audio/mp4' : 'audio/webm',
    );
  }

  /// Mengambil byte per potongan agar tidak dibatasi kecepatannya.
  Stream<List<int>> read(String id, int start, int end) async* {
    const chunk = 1024 * 1024;
    var offset = start;
    var retried = false;
    while (offset < end) {
      final r = await resolve(id);
      final last = (offset + chunk < end ? offset + chunk : end) - 1;
      final req = http.Request('GET', r.url)
        ..headers['Range'] = 'bytes=$offset-$last';
      if (r.userAgent != null) req.headers['User-Agent'] = r.userAgent!;
      final res = await _http.send(req).timeout(const Duration(seconds: 15));
      if (res.statusCode != 206 && res.statusCode != 200) {
        await res.stream.drain<void>();
        if (retried) throw Exception('Streaming ditolak (${res.statusCode})');
        retried = true;
        forget(id);
        continue;
      }
      var received = 0;
      await for (final data in res.stream) {
        received += data.length;
        yield data;
      }
      if (received == 0) throw Exception('Streaming kosong');
      offset += received;
      retried = false;
    }
  }
}

class YtAudioSource extends StreamAudioSource {
  YtAudioSource(this.videoId, {super.tag});
  final String videoId;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final resolver = StreamResolver.instance;
    final info = await resolver.resolve(videoId);
    final from = start ?? 0;
    final to = end ?? info.length;
    return StreamAudioResponse(
      sourceLength: info.length,
      contentLength: to - from,
      offset: from,
      contentType: info.mime,
      stream: resolver.read(videoId, from, to),
    );
  }
}
