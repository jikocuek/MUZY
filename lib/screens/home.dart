import 'package:flutter/material.dart';

import '../app.dart';
import '../models/song.dart';
import '../widgets/common.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _sections = {
    'Sedang Hangat': 'lagu hits indonesia terbaru',
    'Dunia Mendengar': 'top global hits',
    'Santai Sore': 'lagu indie indonesia santai',
    'K-Wave': 'kpop hits terbaru',
  };

  late Future<List<Shelf>> _future = _load();

  Future<List<Shelf>> _load() async {
    Object? error;
    final shelves = await Future.wait(_sections.entries.map((e) async {
      try {
        return Shelf(e.key, await api.search(e.value));
      } catch (x) {
        error = x;
        return Shelf(e.key, const []);
      }
    }));
    final filled = shelves.where((s) => s.songs.isNotEmpty).toList();
    if (filled.isEmpty) throw error ?? Exception('Kosong');
    return filled;
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {}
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
        child: FutureBuilder<List<Shelf>>(
          future: _future,
          builder: (context, snap) {
            final shelves = snap.data;
            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('MUZY',
                          style: serif(52, weight: FontWeight.w900)),
                      Text('$_greeting — edisi hari ini',
                          style: serif(16, color: MuzyColors.muted, italic: true)),
                    ],
                  ),
                ),
                if (snap.connectionState != ConnectionState.done &&
                    shelves == null)
                  const Padding(
                    padding: EdgeInsets.all(80),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snap.hasError)
                  Notice('Gagal memuat. Cek koneksi internetmu.',
                      onRetry: _refresh)
                else if (shelves != null) ...[
                  _Feature(shelves.first),
                  const SectionTitle('Sepuluh Teratas',
                      kicker: 'Tangga lagu'),
                  for (var i = 0;
                      i < shelves.first.songs.length && i < 10;
                      i++)
                    SongTile(
                      song: shelves.first.songs[i],
                      number: i + 1,
                      onTap: () => player.playList(shelves.first.songs, i),
                    ),
                  for (final shelf in shelves.skip(1)) ...[
                    SectionTitle(shelf.title, kicker: 'Pilihan'),
                    _Rail(shelf.songs),
                  ],
                ],
              ],
            );
          },
        ),
      );
}

class _Feature extends StatelessWidget {
  const _Feature(this.shelf);
  final Shelf shelf;

  @override
  Widget build(BuildContext context) {
    final song = shelf.songs.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      child: GestureDetector(
        onTap: () => player.playList(shelf.songs, 0),
        child: AspectRatio(
          aspectRatio: 4 / 5,
          child: Stack(fit: StackFit.expand, children: [
            Artwork(song.artwork, radius: 14),
            const DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.all(Radius.circular(14)),
                gradient: LinearGradient(
                  begin: Alignment.center,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xEE000000)],
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shelf.title.toUpperCase(),
                      style: sans(11,
                          weight: FontWeight.w700,
                          color: MuzyColors.accent,
                          spacing: 2.4)),
                  const SizedBox(height: 6),
                  Text(song.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: serif(34)),
                  const SizedBox(height: 6),
                  Text(song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(14)),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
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
                child: GestureDetector(
                  onTap: () => player.playList(songs, i),
                  child: SizedBox(
                    width: 150,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Artwork(songs[i].thumbnail, size: 150, radius: 10),
                        const SizedBox(height: 8),
                        Text(songs[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: serif(15)),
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
