import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app.dart';

class FloatingNav extends StatelessWidget {
  const FloatingNav({super.key, required this.index, required this.onChanged});
  final int index;
  final ValueChanged<int> onChanged;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Beranda'),
    (Icons.search_rounded, Icons.search_rounded, 'Cari'),
    (Icons.library_music_outlined, Icons.library_music_rounded, 'Koleksi'),
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xD91A1815),
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: MuzyColors.line),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (var i = 0; i < _items.length; i++) _item(i),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _item(int i) {
    final (icon, selectedIcon, label) = _items[i];
    final selected = i == index;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          height: 46,
          padding: EdgeInsets.symmetric(horizontal: selected ? 18 : 14),
          decoration: BoxDecoration(
            color: selected ? MuzyColors.paper : Colors.transparent,
            borderRadius: BorderRadius.circular(23),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(selected ? selectedIcon : icon,
                size: 23,
                color: selected ? MuzyColors.bg : MuzyColors.muted),
            AnimatedSize(
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutCubic,
              child: selected
                  ? Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ExcludeSemantics(
                        child: Text(label,
                            style: sans(13.5,
                                weight: FontWeight.w700,
                                color: MuzyColors.bg)),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ]),
        ),
      ),
    );
  }
}
