import 'package:flutter/material.dart';

import '../app.dart';
import '../models/song.dart';
import 'motion.dart';

class Artwork extends StatelessWidget {
  const Artwork(this.url, {super.key, this.size, this.radius = 12});
  final String url;
  final double? size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    const fallback = ColoredBox(
      color: MuzyColors.surface,
      child: Center(
          child: Icon(Icons.music_note_rounded, color: MuzyColors.muted)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(fit: StackFit.expand, children: [
          fallback,
          Image.network(
            url,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            cacheWidth: size == null
                ? null
                : (size! * MediaQuery.devicePixelRatioOf(context) * 1.8)
                    .round(),
            errorBuilder: (_, __, ___) => fallback,
            frameBuilder: (_, child, frame, sync) => sync
                ? child
                : AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: const Duration(milliseconds: 350),
                    child: child,
                  ),
          ),
        ]),
      ),
    );
  }
}

String formatDuration(Duration d) {
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '${d.inMinutes}:$s';
}

class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    required this.onTap,
    this.number,
  });
  final Song song;
  final VoidCallback onTap;
  final int? number;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([player, library]),
        builder: (context, _) {
          final active = player.current?.id == song.id;
          final fav = library.isFavorite(song.id);
          return Pressable(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              padding: const EdgeInsets.fromLTRB(10, 7, 0, 7),
              decoration: BoxDecoration(
                color: active
                    ? MuzyColors.accent.withValues(alpha: .11)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(children: [
                if (number != null)
                  SizedBox(
                    width: 34,
                    child: Text('$number'.padLeft(2, '0'),
                        style: serif(16,
                            color: number! <= 3
                                ? MuzyColors.accent
                                : MuzyColors.muted,
                            italic: true)),
                  ),
                Stack(alignment: Alignment.center, children: [
                  Artwork(song.thumbnail, size: 54),
                  if (active)
                    Container(
                      width: 54,
                      height: 54,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: StreamBuilder<bool>(
                        stream: player.audio.playingStream,
                        builder: (_, snap) => Equalizer(
                            playing: snap.data ?? player.audio.playing),
                      ),
                    ),
                ]),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(15,
                              weight: FontWeight.w600,
                              color: active
                                  ? MuzyColors.accent
                                  : MuzyColors.paper)),
                      const SizedBox(height: 3),
                      Text(
                        [
                          song.artist,
                          if (song.duration != null)
                            formatDuration(song.duration!),
                        ].join('  ·  '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sans(12.5, color: MuzyColors.muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: fav ? 'Hapus dari favorit' : 'Tambah ke favorit',
                  onPressed: () => library.toggleFavorite(song),
                  icon: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    transitionBuilder: (c, a) =>
                        ScaleTransition(scale: a, child: c),
                    child: Icon(
                      fav
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      key: ValueKey(fav),
                      size: 20,
                      color: fav ? MuzyColors.accent : MuzyColors.muted,
                    ),
                  ),
                ),
              ]),
            ),
          );
        },
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.kicker});
  final String title;
  final String? kicker;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 30, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (kicker != null)
              Row(children: [
                Container(width: 18, height: 2, color: MuzyColors.accent),
                const SizedBox(width: 8),
                Text(kicker!.toUpperCase(),
                    style: sans(10.5,
                        weight: FontWeight.w700,
                        color: MuzyColors.accent,
                        spacing: 2.2)),
              ]),
            const SizedBox(height: 6),
            Text(title, style: serif(28)),
          ],
        ),
      );
}

class Notice extends StatelessWidget {
  const Notice(this.message, {super.key, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Equalizer(size: 28, color: MuzyColors.muted, playing: false),
            const SizedBox(height: 16),
            Text(message,
                textAlign: TextAlign.center,
                style: serif(18,
                    color: MuzyColors.muted, italic: true, height: 1.4)),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                  onPressed: onRetry, child: const Text('Coba lagi')),
            ],
          ]),
        ),
      );
}
