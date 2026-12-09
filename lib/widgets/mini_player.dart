import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../app.dart';
import '../models/song.dart';
import '../screens/now_playing.dart';
import '../services/art_color.dart';
import 'common.dart';
import 'motion.dart';

/// Tinggi baris mini player di dalam dock.
const double kMiniHeight = 64;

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
                onTap: () {
                  HapticFeedback.selectionClick();
                  player.toggle();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 320),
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
                          duration: const Duration(milliseconds: 200),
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

/// Sampul persegi kecil dengan sudut tegas.
class _Cover extends StatelessWidget {
  const _Cover({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context) =>
      Artwork(song.thumbnail, size: 44, radius: 6);
}

/// Garis progres selebar dock di tepi atas mini player.
class _Progress extends StatelessWidget {
  const _Progress({required this.song, required this.color});
  final Song song;
  final Color color;

  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
        stream: player.audio.positionStream,
        builder: (context, snap) {
          final total =
              player.audio.duration ?? song.duration ?? Duration.zero;
          final v = total.inMilliseconds == 0
              ? 0.0
              : ((snap.data ?? Duration.zero).inMilliseconds /
                      total.inMilliseconds)
                  .clamp(0.0, 1.0)
                  .toDouble();
          return TweenAnimationBuilder<double>(
            tween: Tween(end: v),
            duration: const Duration(milliseconds: 260),
            curve: Curves.linear,
            builder: (context, value, _) => Stack(children: [
              const SizedBox(
                  height: 2,
                  width: double.infinity,
                  child: ColoredBox(color: Colors.white10)),
              FractionallySizedBox(
                widthFactor: value,
                child: SizedBox(height: 2, child: ColoredBox(color: color)),
              ),
            ]),
          );
        },
      );
}

/// Isi mini player. Dibungkus [Dock] sehingga lebarnya sama dengan nav.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, required this.song});
  final Song song;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  double _dx = 0;

  void _end(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_dx < -70 || velocity < -500) {
      HapticFeedback.selectionClick();
      player.next();
    } else if (_dx > 70 || velocity > 500) {
      HapticFeedback.selectionClick();
      player.previous();
    }
    setState(() => _dx = 0);
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    return ArtTint(
      url: song.thumbnail,
      builder: (context, color) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openNowPlaying(context),
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) < -200) openNowPlaying(context);
        },
        onHorizontalDragUpdate: (d) =>
            setState(() => _dx += d.primaryDelta ?? 0),
        onHorizontalDragEnd: _end,
        onHorizontalDragCancel: () => setState(() => _dx = 0),
        child: SizedBox(
          height: kMiniHeight,
          child: Column(children: [
            _Progress(song: song, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
                child: Row(children: [
                  _Cover(song: song),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Transform.translate(
                      offset: Offset(_dx * .4, 0),
                      child: _texts(song),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sebelumnya',
                    onPressed: player.previous,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 38, height: 44),
                    icon: const Icon(Icons.skip_previous_rounded, size: 26),
                  ),
                  const PlayButton(
                      size: 42,
                      background: MuzyColors.paper,
                      foreground: MuzyColors.bg),
                  IconButton(
                    tooltip: 'Berikutnya',
                    onPressed: player.next,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 38, height: 44),
                    icon: const Icon(Icons.skip_next_rounded, size: 26),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _texts(Song song) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position:
                Tween(begin: const Offset(0, .4), end: Offset.zero).animate(a),
            child: child,
          ),
        ),
        child: SizedBox(
          key: ValueKey(song.id),
          width: double.infinity,
          child: ListenableBuilder(
            listenable: player,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: serif(15.5, weight: FontWeight.w700)),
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
      );
}
