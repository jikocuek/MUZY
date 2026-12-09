import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../services/feed.dart';
import 'shell.dart';

class Splash extends StatefulWidget {
  const Splash({super.key});

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void initState() {
    super.initState();
    // Beranda mulai dimuat selagi animasi berjalan.
    loadFeed(moods.keys.first).ignore();
    _intro.forward().whenComplete(_open);
  }

  void _open() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 700),
      pageBuilder: (_, __, ___) => const Shell(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween(begin: 1.06, end: 1.0).animate(
              CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    ));
  }

  @override
  void dispose() {
    _intro.dispose();
    _wave.dispose();
    super.dispose();
  }

  double _step(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      Interval(from, to, curve: curve).transform(_intro.value);

  @override
  Widget build(BuildContext context) => Scaffold(
        body: AnimatedBuilder(
          animation: Listenable.merge([_intro, _wave]),
          builder: (context, _) => Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                height: 86,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < 5; i++)
                    Container(
                      width: 9,
                      height: 9 +
                          _step(i * .06, .4 + i * .06, Curves.easeOutBack) *
                              (24 +
                                  42 *
                                      math
                                          .sin(_wave.value * math.pi * 2 +
                                              i * 1.15)
                                          .abs()),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: MuzyColors.accent,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 26),
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (final (i, letter) in ['M', 'U', 'Z', 'Y'].indexed)
                  _rise(
                    _step(.2 + i * .08, .55 + i * .08),
                    Text(letter, style: serif(60, weight: FontWeight.w900)),
                  ),
              ]),
              const SizedBox(height: 10),
              Container(
                width: 150 * _step(.55, .85),
                height: 1.5,
                color: MuzyColors.line,
              ),
              const SizedBox(height: 12),
              _rise(
                _step(.6, .9),
                Text('musik, edisi kamu',
                    style:
                        serif(16, color: MuzyColors.muted, italic: true)),
              ),
            ]),
          ),
        ),
      );

  Widget _rise(double v, Widget child) => Opacity(
        opacity: v.clamp(0.0, 1.0).toDouble(),
        child: Transform.translate(
          offset: Offset(0, 28 * (1 - v)),
          child: child,
        ),
      );
}
