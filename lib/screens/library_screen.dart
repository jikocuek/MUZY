import 'dart:math';

import 'package:flutter/material.dart';

import '../app.dart';
import '../widgets/common.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: library,
        builder: (context, _) {
          final favorites = library.favorites;
          return ListView(
            padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Koleksi',
                        style: serif(44, weight: FontWeight.w800)),
                    Text(
                        '${favorites.length} favorit · ${library.recent.length} riwayat',
                        style: serif(15,
                            color: MuzyColors.muted, italic: true)),
                  ],
                ),
              ),
              if (favorites.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => player.playList(favorites, 0),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Putar semua'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => player.playList(
                            List.of(favorites)..shuffle(Random()), 0),
                        icon: const Icon(Icons.shuffle_rounded),
                        label: const Text('Acak'),
                      ),
                    ),
                  ]),
                ),
              const SectionTitle('Favorit', kicker: 'Disimpan'),
              if (favorites.isEmpty)
                const Notice('Tekan ikon hati untuk menyimpan lagu.'),
              for (var i = 0; i < favorites.length; i++)
                SongTile(
                  song: favorites[i],
                  onTap: () => player.playList(favorites, i),
                ),
              const SectionTitle('Baru Diputar', kicker: 'Riwayat'),
              if (library.recent.isEmpty) const Notice('Belum ada riwayat.'),
              for (final song in library.recent)
                SongTile(song: song, onTap: () => player.playSong(song)),
            ],
          );
        },
      );
}
