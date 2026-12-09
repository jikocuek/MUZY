import 'package:flutter/material.dart';

import '../app.dart';
import '../widgets/common.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: library,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child:
                  Text('Koleksi', style: serif(40, weight: FontWeight.w800)),
            ),
            const SectionTitle('Favorit', kicker: 'Disimpan'),
            if (library.favorites.isEmpty)
              const Notice('Tekan ikon hati untuk menyimpan lagu.'),
            for (var i = 0; i < library.favorites.length; i++)
              SongTile(
                song: library.favorites[i],
                onTap: () => player.playList(library.favorites, i),
              ),
            const SectionTitle('Baru Diputar', kicker: 'Riwayat'),
            if (library.recent.isEmpty) const Notice('Belum ada riwayat.'),
            for (final song in library.recent)
              SongTile(song: song, onTap: () => player.playSong(song)),
          ],
        ),
      );
}
