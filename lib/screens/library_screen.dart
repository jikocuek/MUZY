import 'dart:math';

import 'package:flutter/material.dart';

import '../app.dart';
import '../widgets/common.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _tab = 0; // 0 favorit, 1 riwayat

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: library,
        builder: (context, _) {
          final songs = _tab == 0 ? library.favorites : library.recent;
          final bottom = MediaQuery.paddingOf(context).bottom;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: PageHeader(
                  'Koleksi',
                  subtitle:
                      '${library.favorites.length} favorit · ${library.recent.length} riwayat',
                ),
              ),
              SliverToBoxAdapter(
                child: Segmented(
                  labels: const ['Favorit', 'Riwayat'],
                  index: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
              ),
              if (songs.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Row(children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => player.playList(songs, 0),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Putar semua'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => player.playList(
                              List.of(songs)..shuffle(Random()), 0),
                          icon: const Icon(Icons.shuffle_rounded),
                          label: const Text('Acak'),
                        ),
                      ),
                      if (_tab == 1) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Hapus riwayat',
                          onPressed: library.clearRecent,
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ],
                    ]),
                  ),
                ),
              if (songs.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Notice(_tab == 0
                      ? 'Tekan ikon hati untuk menyimpan lagu.'
                      : 'Belum ada riwayat. Putar lagu dulu.'),
                )
              else
                SliverList.builder(
                  itemCount: songs.length,
                  itemBuilder: (_, i) => SongTile(
                    key: ValueKey('${_tab}_${songs[i].id}'),
                    song: songs[i],
                    onTap: () => player.playList(songs, i),
                  ),
                ),
              SliverToBoxAdapter(child: SizedBox(height: bottom)),
            ],
          );
        },
      );
}
