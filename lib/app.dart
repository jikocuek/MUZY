import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'services/library.dart';
import 'services/lyrics.dart';
import 'services/player.dart';
import 'services/ytmusic.dart';

/// Layanan global aplikasi.
final api = YtMusic();
final lyricsService = LyricsService(api);
final library = Library();
late final PlayerController player;

class MuzyColors {
  static const bg = Color(0xFF0E0D0B);
  static const surface = Color(0xFF191714);
  static const paper = Color(0xFFF3EDE2);
  static const muted = Color(0xFF9C9588);
  static const accent = Color(0xFFFF5A36);
  static const line = Color(0x22F3EDE2);
  static const surfaceHigh = Color(0xFF24211D);
  static const dock = Color(0xFF12110F);
}

/// Gulir dengan pantulan halus di semua halaman.
class MuzyScroll extends MaterialScrollBehavior {
  const MuzyScroll();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}

/// Font tampilan (judul, lirik): Bricolage Grotesque.
/// Nama `serif` dipertahankan agar semua pemanggil tetap jalan; parameter
/// `italic` diabaikan karena Bricolage tidak punya miring asli.
TextStyle serif(double size,
        {FontWeight weight = FontWeight.w700,
        Color color = MuzyColors.paper,
        bool italic = false,
        double height = 1.1}) =>
    GoogleFonts.bricolageGrotesque(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: size >= 24 ? -size * .02 : -.1,
    );

TextStyle sans(double size,
        {FontWeight weight = FontWeight.w400,
        Color color = MuzyColors.paper,
        double spacing = 0}) =>
    GoogleFonts.plusJakartaSans(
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
  return base.copyWith(
    textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme),
    splashFactory: InkRipple.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}
