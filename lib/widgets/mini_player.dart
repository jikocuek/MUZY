import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../app.dart';
import '../screens/now_playing.dart';
import 'common.dart';

class PlayButton extends StatelessWidget {
  const PlayButton({super.key, this.size = 44, this.filled = false});
  final double size;
  final bool filled;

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
            final color = filled ? MuzyColors.bg : MuzyColors.paper;
            return Semantics(
              button: true,
              label: playing ? 'Jeda' : 'Putar',
              child: InkResponse(
                onTap: player.toggle,
                radius: size * .7,
                child: Container(
                  width: size,
                  height: size,
                  decoration: filled
                      ? const BoxDecoration(
                          color: MuzyColors.paper, shape: BoxShape.circle)
                      : null,
                  alignment: Alignment.center,
                  child: loading
                      ? SizedBox(
                          width: size * .4,
                          height: size * .4,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4, color: color),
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
                            size: size * .62,
                            color: color,
                          ),
                        ),
                ),
              ),
            );
          },
        ),
      );
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final song = player.current;
          if (song == null) return const SizedBox.shrink();
          return GestureDetector(
            onTap: () => openNowPlaying(context),
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) < -200) openNowPlaying(context);
            },
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -300) player.next();
              if (v > 300) player.previous();
            },
            child: Container(
              margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: MuzyColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: MuzyColors.line),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
                  child: Row(children: [
                    Hero(
                      tag: 'artwork',
                      child: Artwork(song.thumbnail, size: 46, radius: 8),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: serif(15)),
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
                    const PlayButton(),
                    IconButton(
                      tooltip: 'Berikutnya',
                      onPressed: player.next,
                      icon: const Icon(Icons.skip_next_rounded),
                    ),
                  ]),
                ),
                StreamBuilder<Duration>(
                  stream: player.audio.positionStream,
                  builder: (context, snap) {
                    final total =
                        player.audio.duration ?? song.duration ?? Duration.zero;
                    final value = total.inMilliseconds == 0
                        ? 0.0
                        : (snap.data ?? Duration.zero).inMilliseconds /
                            total.inMilliseconds;
                    return LinearProgressIndicator(
                      value: value.clamp(0.0, 1.0),
                      minHeight: 2,
                      backgroundColor: MuzyColors.line,
                      color: MuzyColors.accent,
                    );
                  },
                ),
              ]),
            ),
          );
        },
      );
}
