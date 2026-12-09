import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../models/song.dart';
import '../services/lyrics.dart';
import 'common.dart';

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
  int _active = -1;
  DateTime _touched = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = player.audio
        .createPositionStream(
          minPeriod: const Duration(milliseconds: 100),
          maxPeriod: const Duration(milliseconds: 150),
        )
        .listen(_onPosition);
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
              duration: const Duration(milliseconds: 520),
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
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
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
          stops: [0, .08, .88, 1],
        ).createShader(rect),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 48, 28, 140),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (lyrics.synced.isEmpty)
                Text(lyrics.plain, style: serif(20, height: 1.7))
              else
                for (var i = 0; i < lyrics.synced.length; i++)
                  _line(i, lyrics.synced[i]),
              const SizedBox(height: 32),
              Text('Sumber lirik: ${lyrics.source}',
                  style: sans(11, color: MuzyColors.muted)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(int i, LyricLine line) {
    final active = i == _active;
    final passed = i < _active;
    return GestureDetector(
      key: _keys[i],
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _touched = DateTime.fromMillisecondsSinceEpoch(0);
        player.audio.seek(line.time);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: AnimatedScale(
          scale: active ? 1 : .9,
          alignment: Alignment.centerLeft,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutBack,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 320),
            style: serif(
              28,
              weight: FontWeight.w600,
              height: 1.25,
              color: active
                  ? MuzyColors.paper
                  : MuzyColors.paper.withValues(alpha: passed ? .22 : .42),
            ),
            child: Text(line.text.isEmpty ? '♪' : line.text),
          ),
        ),
      ),
    );
  }
}
