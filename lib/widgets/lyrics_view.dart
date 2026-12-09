import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../models/song.dart';
import '../services/lyrics.dart';
import 'common.dart';
import 'motion.dart';

class LyricsView extends StatefulWidget {
  const LyricsView({super.key, required this.song});
  final Song song;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView>
    with AutomaticKeepAliveClientMixin {
  Lyrics? _lyrics;
  List<GlobalKey> _keys = [];
  final _active = ValueNotifier<int>(-1);
  StreamSubscription<Duration>? _sub;
  late final Stream<Duration> _positions;
  late final TextStyle _style = serif(28, weight: FontWeight.w700, height: 1.25);
  Duration _shift = Duration.zero;
  int _loadId = 0;
  DateTime _touched = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _positions = player.audio
        .createPositionStream(
          minPeriod: const Duration(milliseconds: 60),
          maxPeriod: const Duration(milliseconds: 100),
        )
        .asBroadcastStream();
    _sub = _positions.listen(_onPosition);
    _load();
  }

  Future<void> _load({bool force = false}) async {
    final id = ++_loadId;
    setState(() => _lyrics = null);
    final result = await lyricsService.fetch(widget.song, force: force);
    if (!mounted || id != _loadId) return;
    setState(() {
      _lyrics = result;
      _keys = List.generate(result.synced.length, (_) => GlobalKey());
    });
    _active.value = -1;
    _onPosition(player.audio.position);
  }

  static int _indexAt(List<LyricLine> lines, Duration at) {
    var lo = 0, hi = lines.length - 1, found = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid].time <= at) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found;
  }

  void _onPosition(Duration position) {
    final lines = _lyrics?.synced ?? const <LyricLine>[];
    if (lines.isEmpty || !mounted) return;
    final at = position - _shift + const Duration(milliseconds: 250);
    final found = _indexAt(lines, at);
    if (found == _active.value) return;
    _active.value = found;
    // Jangan rebut gulir saat pengguna sedang membaca.
    if (DateTime.now().difference(_touched) < const Duration(seconds: 3)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || found < 0 || found >= _keys.length) return;
      final ctx = _keys[found].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: .35,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _nudge(int ms) {
    setState(() => _shift += Duration(milliseconds: ms));
    _touched = DateTime.fromMillisecondsSinceEpoch(0);
    _active.value = -2; // paksa hitung ulang dan gulir
    _onPosition(player.audio.position);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _active.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final lyrics = _lyrics;
    if (lyrics == null) {
      return const Shimmer(
        child: SingleChildScrollView(
          physics: NeverScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(28, 40, 28, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Bone(width: 260, height: 26),
              SizedBox(height: 22),
              Bone(width: 200, height: 26),
              SizedBox(height: 22),
              Bone(width: 290, height: 26),
              SizedBox(height: 22),
              Bone(width: 170, height: 26),
              SizedBox(height: 22),
              Bone(width: 240, height: 26),
            ],
          ),
        ),
      );
    }
    if (lyrics.isEmpty) {
      return Notice(
        'Lirik belum ditemukan di 16 sumber (lrc.red, LRCLIB, KuGou, Genius, YouTube Music, dan lainnya).',
        onRetry: () => _load(force: true),
        retryLabel: 'Cari ulang',
      );
    }
    return Column(children: [
      _toolbar(lyrics),
      Expanded(
        child: NotificationListener<UserScrollNotification>(
          onNotification: (_) {
            _touched = DateTime.now();
            return false;
          },
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.black,
                Colors.black,
                Colors.transparent,
              ],
              stops: [0, .08, .86, 1],
            ).createShader(rect),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 160),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (lyrics.synced.isEmpty)
                    Text(lyrics.plain, style: serif(21, height: 1.75))
                  else
                    for (var i = 0; i < lyrics.synced.length; i++)
                      _line(i, lyrics.synced),
                ],
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _toolbar(Lyrics lyrics) {
    final synced = lyrics.synced.isNotEmpty;
    final shift = _shift.inMilliseconds / 1000;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 12, 0),
      child: Row(children: [
        Expanded(
          child: Text(
            '${lyrics.source} · ${synced ? 'tersinkron' : 'teks'}',
            style: sans(11.5,
                weight: FontWeight.w600,
                color: MuzyColors.muted,
                spacing: .4),
          ),
        ),
        if (synced) ...[
          _mini(Icons.remove_rounded, 'Lirik lebih cepat', () => _nudge(-500)),
          SizedBox(
            width: 44,
            child: Text(
              shift == 0 ? '0s' : '${shift > 0 ? '+' : ''}${shift.toStringAsFixed(1)}s',
              textAlign: TextAlign.center,
              style: sans(11.5, color: MuzyColors.muted),
            ),
          ),
          _mini(Icons.add_rounded, 'Lirik lebih lambat', () => _nudge(500)),
        ],
        _mini(Icons.refresh_rounded, 'Cari ulang',
            () => _load(force: true)),
      ]),
    );
  }

  Widget _mini(IconData icon, String tip, VoidCallback onTap) => IconButton(
        tooltip: tip,
        onPressed: onTap,
        visualDensity: VisualDensity.compact,
        icon: Icon(icon, size: 20, color: MuzyColors.muted),
      );

  Widget _line(int i, List<LyricLine> lines) {
    final line = lines[i];
    return GestureDetector(
      key: _keys[i],
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _touched = DateTime.fromMillisecondsSinceEpoch(0);
        player.audio.seek(line.time + _shift);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: ValueListenableBuilder<int>(
          valueListenable: _active,
          builder: (context, a, _) {
            final active = i == a;
            final d = (i - a).abs();
            final alpha =
                active ? 1.0 : (d == 1 ? .5 : (d == 2 ? .36 : .26));
            return AnimatedOpacity(
              opacity: alpha,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOut,
              child: AnimatedScale(
                scale: active ? 1 : .88,
                alignment: Alignment.centerLeft,
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                child: line.text.isEmpty
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: Equalizer(size: 24, playing: active),
                      )
                    : active
                        ? _sweep(
                            line, i + 1 < lines.length ? lines[i + 1] : null)
                        : Text(line.text, style: _style),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Kata menyala bergantian (perkiraan dari durasi baris).
  Widget _sweep(LyricLine line, LyricLine? next) {
    final words = line.text.split(' ');
    final span =
        (next?.time ?? line.time + const Duration(seconds: 4)) - line.time;
    final millis = (span.inMilliseconds.clamp(600, 7000) * .8).toDouble();
    return StreamBuilder<Duration>(
      stream: _positions,
      builder: (context, snap) {
        final position =
            (snap.data ?? player.audio.position) - _shift;
        final fill =
            ((position - line.time).inMilliseconds / millis).clamp(0.0, 1.0) *
                words.length;
        return Text.rich(
          TextSpan(style: _style, children: [
            for (var w = 0; w < words.length; w++)
              TextSpan(
                text: w == words.length - 1 ? words[w] : '${words[w]} ',
                style: TextStyle(
                  color: Color.lerp(
                    MuzyColors.paper.withValues(alpha: .4),
                    MuzyColors.paper,
                    (fill - w).clamp(0.0, 1.0).toDouble(),
                  ),
                ),
              ),
          ]),
        );
      },
    );
  }
}
