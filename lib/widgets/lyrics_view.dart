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
  StreamSubscription<Duration>? _sub;
  late final Stream<Duration> _positions;
  int _active = -1;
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

  Future<void> _load() async {
    setState(() => _lyrics = null);
    final result = await lyricsService.fetch(widget.song);
    if (!mounted) return;
    setState(() {
      _lyrics = result;
      _keys = List.generate(result.synced.length, (_) => GlobalKey());
      _active = -1;
    });
    _onPosition(player.audio.position);
  }

  void _onPosition(Duration position) {
    final lines = _lyrics?.synced ?? const <LyricLine>[];
    if (lines.isEmpty || !mounted) return;
    final at = position + const Duration(milliseconds: 250);
    var found = -1;
    for (var i = 0; i < lines.length && lines[i].time <= at; i++) {
      found = i;
    }
    if (found == _active) return;
    setState(() => _active = found);
    // Jangan rebut gulir saat pengguna sedang membaca.
    if (DateTime.now().difference(_touched) < const Duration(seconds: 3)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || found < 0 || found >= _keys.length) return;
      final ctx = _keys[found].currentContext;
      if (ctx != null) {
        // Hanya gulir daftar lirik, bukan halaman geser di luarnya.
        Scrollable.of(ctx).position.ensureVisible(
              ctx.findRenderObject()!,
              alignment: .35,
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
            );
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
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
      return Notice('Lirik untuk lagu ini belum tersedia.', onRetry: _load);
    }
    return NotificationListener<UserScrollNotification>(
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
          stops: [0, .1, .85, 1],
        ).createShader(rect),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 48, 28, 160),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (lyrics.synced.isEmpty)
                Text(lyrics.plain, style: serif(21, height: 1.75))
              else
                for (var i = 0; i < lyrics.synced.length; i++)
                  _line(i, lyrics.synced),
              const SizedBox(height: 32),
              Text('Sumber lirik: ${lyrics.source}',
                  style: sans(11, color: MuzyColors.muted)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(int i, List<LyricLine> lines) {
    final line = lines[i];
    final active = i == _active;
    final distance = (i - _active).abs();
    final alpha =
        active ? 1.0 : (distance == 1 ? .42 : (distance == 2 ? .3 : .2));
    return GestureDetector(
      key: _keys[i],
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _touched = DateTime.fromMillisecondsSinceEpoch(0);
        player.audio.seek(line.time);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: AnimatedScale(
          scale: active ? 1 : .86,
          alignment: Alignment.centerLeft,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutBack,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 350),
            style: serif(
              30,
              weight: FontWeight.w700,
              height: 1.25,
              color: MuzyColors.paper.withValues(alpha: alpha),
            ),
            child: line.text.isEmpty
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Equalizer(size: 24, playing: active),
                  )
                : active
                    ? _sweep(line, i + 1 < lines.length ? lines[i + 1] : null)
                    : Text(line.text),
          ),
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
        final position = snap.data ?? player.audio.position;
        final fill =
            ((position - line.time).inMilliseconds / millis).clamp(0.0, 1.0) *
                words.length;
        return Text.rich(TextSpan(children: [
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
        ]));
      },
    );
  }
}
