import 'package:flutter_test/flutter_test.dart';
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
}
