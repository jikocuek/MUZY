import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (_, __, ___) => const NowPlaying(),
    transitionsBuilder: (_, a, __, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(
          CurvedAnimation(
              parent: a,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic)),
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

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ValueListenableBuilder<Song?>(
          valueListenable: player.songNotifier,
          builder: (context, song, _) {
            if (song == null) return const SizedBox.shrink();
            return Stack(fit: StackFit.expand, children: [
              _Backdrop(song: song),
              SafeArea(
                child: Column(children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragEnd: (d) {
                      if ((d.primaryVelocity ?? 0) > 250) {
                        Navigator.pop(context);
                      }
                    },
                    child: _Header(controller: _pages),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pages,
                      physics: const BouncingScrollPhysics(),
                      children: [
                        RepaintBoundary(child: _Cover(song: song)),
                        RepaintBoundary(
                            child: LyricsView(
                                key: ValueKey(song.id), song: song)),
                        const RepaintBoundary(child: _Queue()),
                      ],
                    ),
                  ),
                  const _Controls(),
                ]),
              ),
            ]);
          },
        ),
      );
}

/// Latar buram dari sampul. Gambar kecil + blur ringan agar murah digambar.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: Stack(fit: StackFit.expand, children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 700),
            child: SizedBox.expand(
              key: ValueKey(song.id),
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(
                    sigmaX: 18, sigmaY: 18, tileMode: TileMode.mirror),
                child: Image.network(
                  song.thumbnail,
                  fit: BoxFit.cover,
                  cacheWidth: 128,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) =>
                      const ColoredBox(color: MuzyColors.surface),
                ),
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
                    Color.alphaBlend(
                        color.withValues(alpha: .3), const Color(0x990E0D0B)),
                    const Color(0xF50E0D0B),
                  ],
                ),
              ),
            ),
          ),
        ]),
      );
}

class _Header extends StatelessWidget {
  const _Header({required this.controller});
  final PageController controller;

  static const _labels = ['SAMPUL', 'LIRIK', 'ANTREAN'];

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Row(children: [
          IconButton(
            tooltip: 'Tutup',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                final page = controller.hasClients &&
                        controller.position.haveDimensions
                    ? (controller.page ?? 0)
                    : 0.0;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _labels.length; i++)
                      _tab(i, (1 - (page - i).abs()).clamp(0.0, 1.0)),
                  ],
                );
              },
            ),
          ),
          const SizedBox(width: 48),
        ]),
      );

  Widget _tab(int i, double t) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => controller.animateToPage(i,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_labels[i],
                style: sans(11,
                    weight: FontWeight.w700,
                    spacing: 1.8,
                    color: Color.lerp(
                        MuzyColors.muted, MuzyColors.paper, t)!)),
            const SizedBox(height: 5),
            Container(
              width: 16 * t,
              height: 2,
              decoration: BoxDecoration(
                color: MuzyColors.accent,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ]),
        ),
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
                scale: (snap.data ?? player.audio.playing) ? 1 : .88,
                duration: const Duration(milliseconds: 520),
                curve: Curves.easeOutCubic,
                child: ArtTint(
                  url: song.thumbnail,
                  builder: (context, color) => DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(32),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: .38),
                          blurRadius: 48,
                          offset: const Offset(0, 22),
                        ),
                      ],
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 420),
                      child: SizedBox.expand(
                        key: ValueKey(song.id),
                        child: Artwork(song.artwork, radius: 32, decode: 720),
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

class _Queue extends StatefulWidget {
  const _Queue();

  @override
  State<_Queue> createState() => _QueueState();
}

class _QueueState extends State<_Queue> {
  late final _scroll = ScrollController(
      initialScrollOffset: math.max(0, (player.index - 1) * 76.0));

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: player,
        builder: (context, _) => ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.only(bottom: 24),
          itemCount: player.queue.length,
          itemBuilder: (_, i) => SongTile(
            key: ValueKey('${i}_${player.queue[i].id}'),
            song: player.queue[i],
            number: i + 1,
            onTap: () => player.jumpTo(i),
          ),
        ),
      );
}

class _Controls extends StatelessWidget {
  const _Controls();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _TitleRow(),
          SizedBox(height: 6),
          _SeekBar(),
          SizedBox(height: 4),
          _Buttons(),
        ]),
      );
}

class _TitleRow extends StatelessWidget {
  const _TitleRow();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Song?>(
        valueListenable: player.songNotifier,
        builder: (context, song, _) {
          if (song == null) return const SizedBox.shrink();
          return Row(children: [
            Expanded(
              child: ListenableBuilder(
                listenable: player,
                builder: (context, _) => Column(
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
                            color: player.error == null
                                ? MuzyColors.muted
                                : MuzyColors.accent)),
                  ],
                ),
              ),
            ),
            FavoriteButton(song: song, size: 26),
          ]);
        },
      );
}

class _SeekBar extends StatefulWidget {
  const _SeekBar();

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final song = player.songNotifier.value;
    if (song == null) return const SizedBox.shrink();
    return StreamBuilder<Duration>(
      stream: player.audio.positionStream,
      builder: (context, snap) {
        final total = player.audio.duration ?? song.duration ?? Duration.zero;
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
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: player,
        builder: (context, _) => Row(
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
              onPressed: () {
                HapticFeedback.selectionClick();
                player.previous();
              },
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            const PlayButton(
                size: 76,
                background: MuzyColors.paper,
                foreground: MuzyColors.bg),
            IconButton(
              tooltip: 'Berikutnya',
              iconSize: 38,
              onPressed: () {
                HapticFeedback.selectionClick();
                player.next();
              },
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
      );
}
