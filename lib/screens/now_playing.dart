import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../app.dart';
import '../models/song.dart';
import '../services/art_color.dart';
import '../widgets/common.dart';
import '../widgets/lyrics_view.dart';
import '../widgets/mini_player.dart';
import '../widgets/wave_seek.dart';

void openNowPlaying(BuildContext context) {
  Navigator.of(context).push(PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 420),
    pageBuilder: (_, __, ___) => const NowPlaying(),
    transitionsBuilder: (_, a, __, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero)
          .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
  ));
}

class NowPlaying extends StatefulWidget {
  const NowPlaying({super.key});

  @override
  State<NowPlaying> createState() => _NowPlayingState();
}

class _NowPlayingState extends State<NowPlaying> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final song = player.current;
          if (song == null) return const Scaffold();
          return Scaffold(
            body: Stack(fit: StackFit.expand, children: [
              // Latar buram dari sampul lagu.
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 700),
                child: SizedBox.expand(
                  key: ValueKey(song.id),
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                    child: Artwork(song.thumbnail, radius: 0),
                  ),
                ),
              ),
              ArtTint(
                url: song.thumbnail,
                builder: (context, color) => DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.alphaBlend(color.withValues(alpha: .3),
                            const Color(0x990E0D0B)),
                        const Color(0xF50E0D0B),
                      ],
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Column(children: [
                  GestureDetector(
                    onVerticalDragEnd: (d) {
                      if ((d.primaryVelocity ?? 0) > 250) {
                        Navigator.pop(context);
                      }
                    },
                    child: _header(),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pages,
                      onPageChanged: (p) => setState(() => _page = p),
                      children: [
                        _Cover(song: song),
                        LyricsView(key: ValueKey(song.id), song: song),
                        const _Queue(),
                      ],
                    ),
                  ),
                  const _Controls(),
                ]),
              ),
            ]),
          );
        },
      );

  Widget _header() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(children: [
          IconButton(
            tooltip: 'Tutup',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final (i, label)
                    in ['SAMPUL', 'LIRIK', 'ANTREAN'].indexed)
                  TextButton(
                    onPressed: () => _pages.animateToPage(i,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutCubic),
                    child: Text(label,
                        style: sans(11,
                            weight: FontWeight.w700,
                            spacing: 1.8,
                            color: _page == i ? MuzyColors.paper : MuzyColors.muted)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 48),
        ]),
      );
}

class _Cover extends StatelessWidget {
  const _Cover({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: StreamBuilder<bool>(
              stream: player.audio.playingStream,
              builder: (context, snap) => AnimatedScale(
                scale: (snap.data ?? player.audio.playing) ? 1 : .86,
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutBack,
                child: ArtTint(
                  url: song.thumbnail,
                  builder: (context, color) => Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(32),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: .38),
                          blurRadius: 56,
                          offset: const Offset(0, 24),
                        ),
                      ],
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 450),
                      child: SizedBox.expand(
                        key: ValueKey(song.id),
                        child: Artwork(song.artwork, radius: 32),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _Queue extends StatelessWidget {
  const _Queue();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: player,
        builder: (context, _) => ListView.builder(
          itemCount: player.queue.length,
          itemBuilder: (_, i) => SongTile(
            song: player.queue[i],
            number: i + 1,
            onTap: () => player.jumpTo(i),
          ),
        ),
      );
}

class _Controls extends StatefulWidget {
  const _Controls();

  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  double? _drag;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: player,
        builder: (context, _) => _content(context),
      );

  Widget _content(BuildContext context) {
    final song = player.current!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: serif(26)),
                const SizedBox(height: 4),
                Text(player.error ?? song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(14,
                        color:
                            player.error == null ? MuzyColors.muted : MuzyColors.accent)),
              ],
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
                    color: fav ? MuzyColors.accent : MuzyColors.paper),
              );
            },
          ),
        ]),
        const SizedBox(height: 6),
        StreamBuilder<Duration>(
          stream: player.audio.positionStream,
          builder: (context, snap) {
            final total =
                player.audio.duration ?? song.duration ?? Duration.zero;
            final max = total.inMilliseconds.toDouble();
            final pos =
                (_drag ?? (snap.data ?? Duration.zero).inMilliseconds * 1.0)
                    .clamp(0.0, max)
                    .toDouble();
            return Column(children: [
              ArtTint(
                url: song.thumbnail,
                builder: (context, color) => StreamBuilder<bool>(
                  stream: player.audio.playingStream,
                  builder: (context, playing) => WaveSeek(
                    value: max <= 0 ? 0 : pos / max,
                    playing: playing.data ?? player.audio.playing,
                    color: color,
                    onChanged: (v) => setState(() => _drag = v * max),
                    onChangeEnd: (v) async {
                      await player.audio
                          .seek(Duration(milliseconds: (v * max).round()));
                      if (mounted) setState(() => _drag = null);
                    },
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(formatDuration(Duration(milliseconds: pos.round())),
                      style: sans(11, color: MuzyColors.muted)),
                  Text(formatDuration(total),
                      style: sans(11, color: MuzyColors.muted)),
                ],
              ),
            ]);
          },
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: 'Acak',
              onPressed: player.toggleShuffle,
              icon: Icon(Icons.shuffle_rounded,
                  color: player.audio.shuffleModeEnabled
                      ? MuzyColors.accent
                      : MuzyColors.muted),
            ),
            IconButton(
              tooltip: 'Sebelumnya',
              iconSize: 38,
              onPressed: player.previous,
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            const PlayButton(
                size: 76,
                background: MuzyColors.paper,
                foreground: MuzyColors.bg),
            IconButton(
              tooltip: 'Berikutnya',
              iconSize: 38,
              onPressed: player.next,
              icon: const Icon(Icons.skip_next_rounded),
            ),
            IconButton(
              tooltip: 'Ulangi',
              onPressed: player.cycleRepeat,
              icon: Icon(
                player.audio.loopMode == LoopMode.one
                    ? Icons.repeat_one_rounded
                    : Icons.repeat_rounded,
                color: player.audio.loopMode == LoopMode.off
                    ? MuzyColors.muted
                    : MuzyColors.accent,
              ),
            ),
          ],
        ),
      ]),
    );
  }
}
