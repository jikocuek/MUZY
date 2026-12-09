import 'package:flutter_test/flutter_test.dart';
import 'package:muzy/models/song.dart';
import 'package:muzy/services/lyric_providers.dart';
import 'package:muzy/services/lyrics.dart';
import 'package:muzy/services/ytmusic.dart';

void main() {
  test('parse LRC', () {
    final lines = LyricsService.parseLrc('[00:12.50]b\n[00:01.5]a\nx');
    expect(lines.map((l) => l.text), ['a', 'b']);
    expect(lines.first.time, const Duration(milliseconds: 1500));
  });

  test('parse lagu YT Music', () {
    final songs = YtMusic.parseSongs({
      'contents': [
        {
          'playlistPanelVideoRenderer': {
            'videoId': 'abc',
            'title': {
              'runs': [
                {'text': 'Judul'}
              ]
            },
            'longBylineText': {
              'runs': [
                {'text': 'Artis'}
              ]
            },
            'lengthText': {
              'runs': [
                {'text': '3:05'}
              ]
            },
          }
        }
      ]
    });
    expect(songs.single.artist, 'Artis');
    expect(songs.single.duration, const Duration(seconds: 185));
  });

  test('bersihkan judul dan buat variasi pencarian lirik', () {
    expect(LyricsService.cleanTitle('Judul (Official Video)'), 'Judul');
    final qs = LyricsService.queries(const Song(
        id: 'x', title: 'Artis - Judul (Lyrics)', artist: 'Kanal', thumbnail: ''));
    expect(qs.any((q) => q.title == 'Judul' && q.artist == 'Artis'), isTrue);
  });

  test('token halaman berikutnya', () {
    expect(
      YtMusic.continuationOf({
        'a': {
          'nextContinuationData': {'continuation': 'TOKEN123'}
        }
      }),
      'TOKEN123',
    );
    expect(YtMusic.continuationOf({'a': 1}), isNull);
  });

  test('parse TTML Apple (vokal latar dibuang)', () {
    const ttml = '<tt xmlns="http://www.w3.org/ns/ttml"><body><div>'
        '<p begin="0:12.500" end="0:15.000">'
        '<span begin="0:12.500" end="0:13.000">Halo</span> '
        '<span begin="0:13.000" end="0:15.000">dunia</span>'
        '<span ttm:role="x-bg"><span>(oh)</span></span></p>'
        '</div></body></tt>';
    final lines = LyricProviders.parseTtml(ttml);
    expect(lines.single.text, 'Halo dunia');
    expect(lines.single.time, const Duration(milliseconds: 12500));
  });

  test('jawaban penyedia berbungkus JSON', () {
    final lines = LyricProviders.parseProvider(
        '{"lyrics":"[00:01.00]a\\n[00:02.00]b"}');
    expect(lines!.map((l) => l.text), ['a', 'b']);
    expect(LyricProviders.parseProvider('{"error":"nope","lyrics":"x"}'),
        isNull);
  });

  test('LRC enhanced: waktu per kata dibuang', () {
    final lines = LyricsService.parseLrc('[00:01.00]<00:01.00>Halo <00:01.50>dunia');
    expect(lines.single.text, 'Halo dunia');
  });
}
