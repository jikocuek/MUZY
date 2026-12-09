import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../models/song.dart';
import 'mini_player.dart';

/// Dock datar selebar layar: mini player di atas, navigasi teks di bawah.
/// Tanpa kapsul melayang, tanpa ikon generik; hanya garis, tipografi, dan
/// satu penanda aksen yang bergeser.
class Dock extends StatelessWidget {
  const Dock({super.key, required this.index, required this.onChanged});
  final int index;
  final ValueChanged<int> onChanged;

  static const double navHeight = 56;
  static const double gap = 0;

  static double heightFor(bool hasSong) =>
      navHeight + (hasSong ? kMiniHeight : 0);

  static const _labels = ['Beranda', 'Cari', 'Koleksi'];

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          color: MuzyColors.dock,
          border: Border(top: BorderSide(color: MuzyColors.line)),
        ),
        child: SafeArea(
          top: false,
          child: RepaintBoundary(
            child: ValueListenableBuilder<Song?>(
              valueListenable: player.songNotifier,
              builder: (context, song, _) => AnimatedSize(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (song != null)
                    MiniPlayer(key: const ValueKey('mini'), song: song),
                  _NavBar(index: index, onChanged: onChanged),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onChanged});
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    const labels = Dock._labels;
    return SizedBox(
      height: Dock.navHeight,
      child: LayoutBuilder(builder: (context, box) {
        final cell = box.maxWidth / labels.length;
        return Stack(children: [
          // Penanda aktif: blok aksen tipis di tepi atas, bergeser antar tab.
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            left: cell * index + (cell - 28) / 2,
            top: 0,
            width: 28,
            height: 3,
            child: const ColoredBox(color: MuzyColors.accent),
          ),
          Row(children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(child: _item(i, labels[i])),
          ]),
        ]);
      }),
    );
  }

  Widget _item(int i, String label) {
    final selected = i == index;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!selected) HapticFeedback.selectionClick();
          onChanged(i);
        },
        child: ExcludeSemantics(
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 220),
              style: sans(13.5,
                  weight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? MuzyColors.paper : MuzyColors.muted,
                  spacing: .2),
              child: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}
