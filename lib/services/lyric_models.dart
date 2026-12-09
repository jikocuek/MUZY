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

final _lrcStamp = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
final _wordStamp = RegExp(r'<\d{1,3}:\d{2}[.:]\d{2,3}>');

/// LRC biasa maupun LRC "enhanced" (penanda waktu per kata dibuang,
/// waktu baris dipakai).
List<LyricLine> parseLrcText(String lrc) {
  final lines = <LyricLine>[];
  for (final raw in lrc.split('\n')) {
    final matches = _lrcStamp.allMatches(raw).toList();
    if (matches.isEmpty) continue;
    var text = raw.substring(matches.last.end).replaceAll(_wordStamp, '');
    if (text.startsWith('<R>')) text = text.substring(3);
    text = decodeEntities(text).trim();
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

String decodeEntities(String text) {
  if (!text.contains('&')) return text;
  return text
      .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'),
          (m) => _codePoint(m, 16))
      .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => _codePoint(m, 10))
      .replaceAll('&apos;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
}

String _codePoint(Match m, int radix) {
  final v = int.tryParse(m.group(1)!, radix: radix);
  return (v != null && v > 0 && v <= 0x10FFFF)
      ? String.fromCharCode(v)
      : m.group(0)!;
}
