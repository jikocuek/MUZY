import 'package:flutter/material.dart';

import '../app.dart';

/// Mengambil warna utama dari sampul lagu, dengan cache.
final _colors = <String, Color>{};
final _pending = <String, Future<Color>>{};

Future<Color> _extract(String url) async {
  try {
    final scheme = await ColorScheme.fromImageProvider(
      provider: ResizeImage(NetworkImage(url), width: 96),
      brightness: Brightness.dark,
    );
    return _colors[url] = scheme.primary;
  } catch (_) {
    return MuzyColors.accent;
  } finally {
    _pending.remove(url);
  }
}

class ArtTint extends StatelessWidget {
  const ArtTint({super.key, required this.url, required this.builder});
  final String url;
  final Widget Function(BuildContext context, Color color) builder;

  @override
  Widget build(BuildContext context) {
    final known = _colors[url];
    return FutureBuilder<Color>(
      future: known != null
          ? null
          : _pending.putIfAbsent(url, () => _extract(url)),
      builder: (context, snap) => TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: known ?? snap.data ?? MuzyColors.accent),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        builder: (context, color, _) =>
            builder(context, color ?? MuzyColors.accent),
      ),
    );
  }
}
