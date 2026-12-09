import 'package:flutter/material.dart';

import '../widgets/floating_nav.dart';
import '../widgets/mini_player.dart';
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
    duration: const Duration(milliseconds: 360),
    value: 1,
  );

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
  Widget build(BuildContext context) => Scaffold(
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: FadeTransition(
            opacity: CurvedAnimation(parent: _fade, curve: Curves.easeOut),
            child: IndexedStack(
              index: _tab,
              children: const [HomeScreen(), SearchScreen(), LibraryScreen()],
            ),
          ),
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MiniPlayer(),
            FloatingNav(index: _tab, onChanged: _select),
          ],
        ),
      );
}
