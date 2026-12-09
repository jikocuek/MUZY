import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../models/song.dart';
import '../services/feed.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _mood = moods.keys.first;
  late Future<List<Shelf>> _future = loadFeed(_mood);
  int _edition = 0;

  Future<void> _refresh() async {
    final next = loadFeed(_mood, refresh: true);
    setState(() {
      _future = next;
      _edition++;
    });
    try {
      await next;
    } catch (_) {}
  }

  void _pick(String mood) {
    if (mood == _mood) return;
    setState(() {
      _mood = mood;
      _future = loadFeed(mood);
      _edition++;
    });
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 11) return 'Selamat pagi';
    if (h < 15) return 'Selamat siang';
    if (h < 19) return 'Selamat sore';
    return 'Selamat malam';
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return RefreshIndicator(
      onRefresh: _refresh,
      color: MuzyColors.accent,
      backgroundColor: MuzyColors.surface,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _header()),
          SliverPersistentHeader(
            pinned: true,
            delegate: _PillBar(_mood, _pick),
          ),
          FutureBuilder<List<Shelf>>(
            key: ValueKey(_edition),
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const SliverToBoxAdapter(child: HomeSkeleton());
              }
              if (snap.hasError || snap.data == null) {
                return SliverFillRemaining(
                  hasScrollBody: false,
                  child: Notice('Gagal memuat. Cek koneksi internetmu.',
                      onRetry: _refresh),
                );
              }
              return _content(snap.data!, bottom);
            },
          ),
        ],
      ),
    );
  }

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('MUZY', style: serif(50, weight: FontWeight.w900)),
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 12),
                  child: StreamBuilder<bool>(
                    stream: player.audio.playingStream,
                    builder: (_, snap) =>
                        Equalizer(playing: snap.data ?? false),
                  ),
                ),
              ],
            ),
            Text('$_greeting — edisi hari ini',
                style: serif(16, color: MuzyColors.muted, italic: true)),
          ],
        ),
      );

  Widget _content(List<Shelf> shelves, double bottom) {
    final top = shelves.first;
    final count = math.min(top.songs.length, 10);
    return SliverMainAxisGroup(slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Reveal(child: _HeroDeck(top)),
        ),
      ),
      SliverToBoxAdapter(
        child: SectionTitle(top.title, kicker: 'Tangga lagu'),
      ),
      SliverList.builder(
        itemCount: count,
        itemBuilder: (_, i) {
          final tile = SongTile(
            song: top.songs[i],
            number: i + 1,
            onTap: () => player.playList(top.songs, i),
          );
          return i < 5 ? Reveal(order: i, child: tile) : tile;
        },
      ),
      for (final shelf in shelves.skip(1)) ...[
        SliverToBoxAdapter(
          child: SectionTitle(shelf.title, kicker: 'Pilihan'),
        ),
        SliverToBoxAdapter(child: _Rail(shelf.songs)),
      ],
      SliverToBoxAdapter(child: SizedBox(height: bottom)),
    ]);
  }
}

/// Deretan mood yang menempel di atas saat menggulir.
class _PillBar extends SliverPersistentHeaderDelegate {
  _PillBar(this.selected, this.onPick);
  final String selected;
  final ValueChanged<String> onPick;

  @override
  double get minExtent => 58;
  @override
  double get maxExtent => 58;

  @override
  Widget build(
          BuildContext context, double shrinkOffset, bool overlapsContent) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: MuzyColors.bg,
          border: Border(
            bottom: BorderSide(
              color: overlapsContent ? MuzyColors.line : Colors.transparent,
            ),
          ),
        ),
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 9, 12, 9),
          children: [for (final mood in moods.keys) _pill(mood)],
        ),
      );

  Widget _pill(String mood) {
    final on = mood == selected;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        onTap: () => onPick(mood),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: on ? MuzyColors.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border:
                Border.all(color: on ? MuzyColors.accent : MuzyColors.line),
          ),
          child: Text(mood,
              style: sans(13,
                  weight: FontWeight.w700,
                  color: on ? MuzyColors.bg : MuzyColors.paper)),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_PillBar old) => old.selected != selected;
}

/// Kartu sampul besar yang bisa digeser, dengan efek paralaks.
class _HeroDeck extends StatefulWidget {
  const _HeroDeck(this.shelf);
  final Shelf shelf;

  @override
  State<_HeroDeck> createState() => _HeroDeckState();
}

class _HeroDeckState extends State<_HeroDeck> {
  final _pages = PageController(viewportFraction: .84);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final songs = widget.shelf.songs.take(6).toList();
    return AspectRatio(
      aspectRatio: .98,
      child: PageView.builder(
        controller: _pages,
        physics: const BouncingScrollPhysics(),
        itemCount: songs.length,
        itemBuilder: (context, i) => AnimatedBuilder(
          animation: _pages,
          builder: (context, _) {
            var delta = 0.0;
            if (_pages.hasClients && _pages.position.haveDimensions) {
              delta = (_pages.page ?? 0) - i;
            }
            final away = delta.abs().clamp(0.0, 1.0).toDouble();
            return Transform.scale(
              scale: 1 - away * .08,
              child: _card(songs[i], i, delta),
            );
          },
        ),
      ),
    );
  }

  Widget _card(Song song, int i, double delta) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Pressable(
          onTap: () => player.playList(widget.shelf.songs, i),
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Stack(fit: StackFit.expand, children: [
                Transform.translate(
                  offset: Offset(delta * 30, 0),
                  child: Transform.scale(
                    scale: 1.18,
                    child: Artwork(song.artwork, radius: 0, decode: 640),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.center,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xF2000000)],
                    ),
                  ),
                ),
                Positioned(
                  top: 14,
                  right: 18,
                  child: Text('${i + 1}'.padLeft(2, '0'),
                      style: serif(34, italic: true)),
                ),
                Positioned(
                  left: 20,
                  right: 16,
                  bottom: 18,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(song.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: serif(28)),
                            const SizedBox(height: 6),
                            Text(song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: sans(14)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      const CircleAvatar(
                        radius: 26,
                        backgroundColor: MuzyColors.accent,
                        child: Icon(Icons.play_arrow_rounded,
                            size: 32, color: MuzyColors.bg),
                      ),
                    ],
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _Rail extends StatelessWidget {
  const _Rail(this.songs);
  final List<Song> songs;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 218,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemExtent: 168,
          itemCount: math.min(songs.length, 12),
          itemBuilder: (context, i) => Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Pressable(
              onTap: () => player.playList(songs, i),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Artwork(songs[i].thumbnail, size: 154, radius: 20),
                  const SizedBox(height: 10),
                  Text(songs[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: serif(15)),
                  const SizedBox(height: 2),
                  Text(songs[i].artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(12, color: MuzyColors.muted)),
                ],
              ),
            ),
          ),
        ),
      );
}
