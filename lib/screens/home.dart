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
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('MUZY', style: serif(52, weight: FontWeight.w900)),
                      Padding(
                        padding: const EdgeInsets.only(left: 6, bottom: 12),
                        child: StreamBuilder<bool>(
                          stream: player.audio.playingStream,
                          builder: (_, snap) =>
                              Equalizer(playing: snap.data ?? false),
                        ),
                      ),
                    ],
                  ),
                  Text('$_greeting — edisi hari ini',
                      style:
                          serif(16, color: MuzyColors.muted, italic: true)),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [for (final mood in moods.keys) _pill(mood)],
              ),
            ),
            FutureBuilder<List<Shelf>>(
              key: ValueKey(_edition),
              future: _future,
              builder: (context, snap) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                child: snap.connectionState != ConnectionState.done
                    ? const HomeSkeleton()
                    : snap.hasError || snap.data == null
                        ? Notice('Gagal memuat. Cek koneksi internetmu.',
                            onRetry: _refresh)
                        : _content(snap.data!),
              ),
            ),
          ],
        ),
      );

  Widget _pill(String mood) {
    final selected = mood == _mood;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        onTap: () => _pick(mood),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: selected ? MuzyColors.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: selected ? MuzyColors.accent : MuzyColors.line),
          ),
          child: Text(mood,
              style: sans(13,
                  weight: FontWeight.w700,
                  color: selected ? MuzyColors.bg : MuzyColors.paper)),
        ),
      ),
    );
  }

  Widget _content(List<Shelf> shelves) {
    final top = shelves.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        Reveal(child: _HeroDeck(top)),
        Reveal(
          order: 1,
          child: SectionTitle(top.title, kicker: 'Tangga lagu'),
        ),
        for (var i = 0; i < top.songs.length && i < 10; i++)
          Reveal(
            order: i + 2,
            child: SongTile(
              song: top.songs[i],
              number: i + 1,
              onTap: () => player.playList(top.songs, i),
            ),
          ),
        for (final shelf in shelves.skip(1)) ...[
          SectionTitle(shelf.title, kicker: 'Pilihan'),
          _Rail(shelf.songs),
        ],
      ],
    );
  }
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
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(fit: StackFit.expand, children: [
              Transform.translate(
                offset: Offset(delta * 30, 0),
                child: Transform.scale(
                  scale: 1.18,
                  child: Artwork(song.artwork, radius: 0),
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
                              style: serif(30)),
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
      );
}

class _Rail extends StatelessWidget {
  const _Rail(this.songs);
  final List<Song> songs;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < songs.length && i < 12; i++)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Pressable(
                  onTap: () => player.playList(songs, i),
                  child: SizedBox(
                    width: 154,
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
          ],
        ),
      );
}
