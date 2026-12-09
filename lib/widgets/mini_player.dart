import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../app.dart';
import '../models/song.dart';
import '../screens/now_playing.dart';
import '../services/art_color.dart';
import 'common.dart';
import 'motion.dart';

class PlayButton extends StatelessWidget {
  const PlayButton({
    super.key,
    this.size = 44,
    this.background,
    this.foreground = MuzyColors.paper,
  });
  final double size;
  final Color? background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => StreamBuilder<PlayerState>(
        stream: player.audio.playerStateStream,
        builder: (context, snap) => ListenableBuilder(
          listenable: player,
          builder: (context, _) {
            final state = snap.data ?? player.audio.playerState;
            final loading = player.error == null &&
                (state.processingState == ProcessingState.loading ||
                    state.processingState == ProcessingState.buffering);
            final playing = player.error == null &&
                state.playing &&
                state.processingState != ProcessingState.completed;
            return Semantics(
              button: true,
              label: playing ? 'Jeda' : 'Putar',
              child: Pressable(
                onTap: player.toggle,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOutCubic,
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: background ?? Colors.transparent,
                    borderRadius: BorderRadius.circular(
                        playing ? size * .34 : size * .5),
                  ),
                  child: loading
                      ? SizedBox(
                          width: size * .38,
                          height: size * .38,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4, color: foreground),
                        )
                      : AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (c, a) =>
                              ScaleTransition(scale: a, child: c),
                          child: Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            key: ValueKey(playing),
                            size: size * .6,
                            color: foreground,
                          ),
                        ),
                ),
              ),
            );
          },
        ),
      );
}

/// Piringan berputar dengan cincin progres.
class _Disc extends StatefulWidget {
  const _Disc({required this.song, required this.color});
  final Song song;
  final Color color;

  @override
  State<_Disc> createState() => _DiscState();
}

class _DiscState extends State<_Disc> with SingleTickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(seconds: 10));

  StreamSubscription<bool>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = player.audio.playingStream.listen(_sync);
  }

  void _sync(bool playing) {
    if (!mounted) return;
    if (playing) {
      _spin.repeat();
    } else {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
        stream: player.audio.positionStream,
        builder: (context, snap) {
          final total =
              player.audio.duration ?? widget.song.duration ?? Duration.zero;
          final value = total.inMilliseconds == 0
              ? 0.0
              : (snap.data ?? Duration.zero).inMilliseconds /
                  total.inMilliseconds;
          return CustomPaint(
            foregroundPainter:
                _RingPainter(value.clamp(0.0, 1.0).toDouble(), widget.color),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: RotationTransition(
                turns: _spin,
                child: Stack(alignment: Alignment.center, children: [
                  Artwork(widget.song.thumbnail, size: 46, radius: 23),
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: MuzyColors.bg,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white54),
                    ),
                  ),
                ]),
              ),
            ),
          );
        },
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1.5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = Colors.white12;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint);
    canvas.drawArc(
        rect, -math.pi / 2, math.pi * 2 * value, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color;
}

class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key});

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  double _dx = 0;

  void _end(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_dx < -70 || velocity < -500) {
      player.next();
    } else if (_dx > 70 || velocity > 500) {
      player.previous();
    }
    setState(() => _dx = 0);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final song = player.current;
          return AnimatedSize(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            child: song == null
                ? const SizedBox(width: double.infinity)
                : _card(context, song),
          );
        },
      );

  Widget _card(BuildContext context, Song song) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: GestureDetector(
          onTap: () => openNowPlaying(context),
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < -200) openNowPlaying(context);
          },
          onHorizontalDragUpdate: (d) =>
              setState(() => _dx += d.primaryDelta ?? 0),
          onHorizontalDragEnd: _end,
          onHorizontalDragCancel: () => setState(() => _dx = 0),
          child: ArtTint(
            url: song.thumbnail,
            builder: (context, color) => ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: color.withValues(alpha: .35)),
                    gradient: LinearGradient(colors: [
                      Color.alphaBlend(color.withValues(alpha: .34),
                          const Color(0xE61A1815)),
                      const Color(0xE61A1815),
                    ]),
                  ),
                  child: Row(children: [
                    _Disc(song: song, color: color),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Transform.translate(
                        offset: Offset(_dx * .4, 0),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 320),
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: SlideTransition(
                              position: Tween(
                                      begin: const Offset(0, .5),
                                      end: Offset.zero)
                                  .animate(a),
                              child: child,
                            ),
                          ),
                          child: SizedBox(
                            key: ValueKey(song.id),
                            width: double.infinity,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(song.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: serif(16)),
                                const SizedBox(height: 2),
                                Text(player.error ?? song.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: sans(12,
                                        color: player.error == null
                                            ? MuzyColors.muted
                                            : MuzyColors.accent)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    ListenableBuilder(
                      listenable: library,
                      builder: (_, __) {
                        final fav = library.isFavorite(song.id);
                        return IconButton(
                          tooltip: 'Favorit',
                          onPressed: () => library.toggleFavorite(song),
                          icon: Icon(
                            fav
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 21,
                            color: fav ? color : MuzyColors.paper,
                          ),
                        );
                      },
                    ),
                    PlayButton(
                        size: 46,
                        background: MuzyColors.paper,
                        foreground: MuzyColors.bg),
                    const SizedBox(width: 2),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}
