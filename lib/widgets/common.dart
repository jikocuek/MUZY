import 'package:flutter/material.dart';

import '../app.dart';
import '../models/song.dart';
import 'motion.dart';

class Artwork extends StatelessWidget {
  const Artwork(this.url,
      {super.key, this.size, this.radius = 12, this.decode});
  final String url;
  final double? size;
  final double radius;

  /// Lebar decode (piksel). Menghemat memori untuk gambar besar.
  final int? decode;

  @override
  Widget build(BuildContext context) {
    const fallback = ColoredBox(
      color: MuzyColors.surface,
      child: Center(
          child: Icon(Icons.music_note_rounded, color: MuzyColors.muted)),
    );
    final cache = decode ??
        (size == null
            ? null
            : (size! * MediaQuery.devicePixelRatioOf(context) * 1.5).round());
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
            filterQuality: FilterQuality.medium,
            cacheWidth: cache,
            errorBuilder: (_, __, ___) => fallback,
            frameBuilder: (_, child, frame, sync) => sync
                ? child
                : AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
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
  if (d.inHours > 0) {
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    return '${d.inHours}:$m:$s';
  }
  return '${d.inMinutes}:$s';
}

/// Baris lagu. Hanya bagian "aktif" dan "favorit" yang dibangun ulang saat
/// status berubah, jadi daftar panjang tetap ringan.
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
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: ValueListenableBuilder<Song?>(
          valueListenable: player.songNotifier,
          builder: (context, current, _) {
            final active = current?.id == song.id;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOut,
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              padding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
              decoration: BoxDecoration(
                color: active
                    ? MuzyColors.accent.withValues(alpha: .12)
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
                FavoriteButton(song: song, size: 20),
              ]),
            );
          },
        ),
      );
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.song, this.size = 22});
  final Song song;
  final double size;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Set<String>>(
        valueListenable: library.favIds,
        builder: (context, ids, _) {
          final fav = ids.contains(song.id);
          return IconButton(
            tooltip: fav ? 'Hapus dari favorit' : 'Tambah ke favorit',
            onPressed: () => library.toggleFavorite(song),
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(
                fav
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                key: ValueKey(fav),
                size: size,
                color: fav ? MuzyColors.accent : MuzyColors.muted,
              ),
            ),
          );
        },
      );
}

/// Judul halaman yang seragam di semua tab.
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: serif(42, weight: FontWeight.w800)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!,
                      style: serif(15, color: MuzyColors.muted, italic: true)),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.kicker, this.action});
  final String title;
  final String? kicker;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 28, 12, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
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
                Text(title, style: serif(26)),
              ],
            ),
          ),
          if (action != null) action!,
        ]),
      );
}

class Notice extends StatelessWidget {
  const Notice(this.message, {super.key, this.onRetry, this.retryLabel});
  final String message;
  final VoidCallback? onRetry;
  final String? retryLabel;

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
              const SizedBox(height: 18),
              FilledButton(
                  onPressed: onRetry,
                  child: Text(retryLabel ?? 'Coba lagi')),
            ],
          ]),
        ),
      );
}

/// Pilihan bergeser dengan penanda yang meluncur halus.
class Segmented extends StatelessWidget {
  const Segmented({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final n = labels.length;
    return Padding(
      padding: padding,
      child: Container(
        height: 42,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: MuzyColors.surface,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: MuzyColors.line),
        ),
        child: Stack(children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            alignment: Alignment(n == 1 ? 0 : -1 + 2 * index / (n - 1), 0),
            child: FractionallySizedBox(
              widthFactor: 1 / n,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: MuzyColors.paper,
                  borderRadius: BorderRadius.circular(17),
                ),
              ),
            ),
          ),
          Row(children: [
            for (var i = 0; i < n; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 240),
                      style: sans(13,
                          weight: FontWeight.w700,
                          color: i == index
                              ? MuzyColors.bg
                              : MuzyColors.muted),
                      child: Text(labels[i]),
                    ),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
}
