import 'package:flutter/material.dart';

import '../app.dart';
import '../widgets/mini_player.dart';
import 'home.dart';
import 'library_screen.dart';
import 'search.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _tab,
            children: const [HomeScreen(), SearchScreen(), LibraryScreen()],
          ),
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MiniPlayer(),
            NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) {
                FocusScope.of(context).unfocus();
                setState(() => _tab = i);
              },
              height: 66,
              backgroundColor: MuzyColors.bg,
              indicatorColor: MuzyColors.accent.withValues(alpha: .18),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded, color: MuzyColors.accent),
                  label: 'Beranda',
                ),
                NavigationDestination(
                  icon: Icon(Icons.search_rounded),
                  selectedIcon: Icon(Icons.search_rounded, color: MuzyColors.accent),
                  label: 'Cari',
                ),
                NavigationDestination(
                  icon: Icon(Icons.library_music_outlined),
                  selectedIcon:
                      Icon(Icons.library_music_rounded, color: MuzyColors.accent),
                  label: 'Koleksi',
                ),
              ],
            ),
          ],
        ),
      );
}
