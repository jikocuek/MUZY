import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'services/library.dart';
import 'services/lyrics.dart';
import 'services/player.dart';
import 'services/ytmusic.dart';

/// Layanan global aplikasi.
final api = YtMusic();
final lyricsService = LyricsService();
final library = Library();
late final PlayerController player;

class MuzyColors {
  static const bg = Color(0xFF0E0D0B);
  static const surface = Color(0xFF191714);
  static const paper = Color(0xFFF3EDE2);
  static const muted = Color(0xFF9C9588);
  static const accent = Color(0xFFFF5A36);
  static const line = Color(0x22F3EDE2);
}

TextStyle serif(double size,
        {FontWeight weight = FontWeight.w600,
        Color color = MuzyColors.paper,
        bool italic = false,
        double height = 1.1}) =>
    GoogleFonts.fraunces(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    );

TextStyle sans(double size,
        {FontWeight weight = FontWeight.w400,
        Color color = MuzyColors.paper,
        double spacing = 0}) =>
    GoogleFonts.dmSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: spacing,
    );

ThemeData muzyTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: MuzyColors.accent,
      brightness: Brightness.dark,
    ).copyWith(primary: MuzyColors.accent, surface: MuzyColors.bg),
    scaffoldBackgroundColor: MuzyColors.bg,
  );
  return base.copyWith(textTheme: GoogleFonts.dmSansTextTheme(base.textTheme));
}
