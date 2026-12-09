import 'package:flutter/material.dart';

import '../app.dart';
import '../models/song.dart';
import '../widgets/dock.dart';
import 'home.dart';
import 'library_screen.dart';
import 'search.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  int _tab = 0;
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  late final Animation<double> _opacity =
      CurvedAnimation(parent: _fade, curve: Curves.easeOut);

  static const _pages = [
    RepaintBoundary(child: HomeScreen()),
    RepaintBoundary(child: SearchScreen()),
    RepaintBoundary(child: LibraryScreen()),
  ];

  void _select(int i) {
    if (i == _tab) return;
    FocusScope.of(context).unfocus();
    setState(() => _tab = i);
    _fade.forward(from: 0);
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _tab == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _select(0);
        },
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: ValueListenableBuilder<Song?>(
            valueListenable: player.songNotifier,
            builder: (context, song, _) {
              final mq = MediaQuery.of(context);
              // Ruang di bawah daftar supaya item terakhir tidak tertutup dock.
              final inset = mq.padding.bottom +
                  Dock.gap +
                  Dock.heightFor(song != null) +
                  16;
              return Stack(children: [
                Positioned.fill(
                  child: MediaQuery(
                    data: mq.copyWith(
                        padding: mq.padding.copyWith(bottom: inset)),
                    child: SafeArea(
                      bottom: false,
                      child: FadeTransition(
                        opacity: _opacity,
                        child: IndexedStack(index: _tab, children: _pages),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Dock(index: _tab, onChanged: _select),
                ),
              ]);
            },
          ),
        ),
      );
}
