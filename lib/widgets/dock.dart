import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../models/song.dart';
import 'mini_player.dart';

/// Satu kapsul melayang: mini player di atas, navigasi di bawah.
/// Lebar, sudut, dan warnanya sama sehingga keduanya terlihat satu kesatuan.
class Dock extends StatelessWidget {
  const Dock({super.key, required this.index, required this.onChanged});
  final int index;
  final ValueChanged<int> onChanged;

  static const double navHeight = 62;
  static const double side = 14;
  static const double gap = 12;
  static const double radius = 30;

  static double heightFor(bool hasSong) =>
      navHeight + (hasSong ? kMiniHeight : 0);

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Beranda'),
    (Icons.search_rounded, Icons.search_rounded, 'Cari'),
    (Icons.library_music_outlined, Icons.library_music_rounded, 'Koleksi'),
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(side, 0, side, gap),
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: MuzyColors.dock,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: MuzyColors.line),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: ValueListenableBuilder<Song?>(
                  valueListenable: player.songNotifier,
                  builder: (context, song, _) => AnimatedSize(
                    duration: const Duration(milliseconds: 380),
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
    const items = Dock._items;
    return SizedBox(
      height: Dock.navHeight,
      child: LayoutBuilder(builder: (context, box) {
        final cell = box.maxWidth / items.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
            left: cell * index + 8,
            top: 7,
            bottom: 7,
            width: cell - 16,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: MuzyColors.paper.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(22),
              ),
            ),
          ),
          Row(children: [
            for (var i = 0; i < items.length; i++)
              Expanded(child: _item(i, items[i])),
          ]),
        ]);
      }),
    );
  }

  Widget _item(int i, (IconData, IconData, String) item) {
    final (icon, selectedIcon, label) = item;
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
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: selected ? 1.08 : 1,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutBack,
                child: Icon(selected ? selectedIcon : icon,
                    size: 23,
                    color: selected ? MuzyColors.accent : MuzyColors.muted),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 260),
                style: sans(10.5,
                    weight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? MuzyColors.paper : MuzyColors.muted,
                    spacing: .3),
                child: Text(label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
