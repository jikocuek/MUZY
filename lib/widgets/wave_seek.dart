import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';

/// Slider bergelombang; gelombangnya bergerak saat lagu diputar.
class WaveSeek extends StatefulWidget {
  const WaveSeek({
    super.key,
    required this.value,
    required this.playing,
    required this.color,
    required this.onChanged,
    required this.onChangeEnd,
  });
  final double value; // 0..1
  final bool playing;
  final Color color;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  State<WaveSeek> createState() => _WaveSeekState();
}

class _WaveSeekState extends State<WaveSeek>
    with SingleTickerProviderStateMixin {
  late final AnimationController _phase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  double _last = 0;

  @override
  void initState() {
    super.initState();
    if (widget.playing) _phase.repeat();
  }

  @override
  void didUpdateWidget(WaveSeek old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_phase.isAnimating) _phase.repeat();
    if (!widget.playing && _phase.isAnimating) _phase.stop();
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  void _move(Offset local, double width) {
    _last = (local.dx / width).clamp(0.0, 1.0).toDouble();
    widget.onChanged(_last);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Semantics(
          slider: true,
          label: 'Posisi lagu',
          value: '${(widget.value * 100).round()}%',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              _move(d.localPosition, box.maxWidth);
              widget.onChangeEnd(_last);
            },
            onHorizontalDragStart: (d) =>
                _move(d.localPosition, box.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _move(d.localPosition, box.maxWidth),
            onHorizontalDragEnd: (_) => widget.onChangeEnd(_last),
            child: CustomPaint(
              size: Size(box.maxWidth, 36),
              painter: _WavePainter(_phase, widget.value, widget.color,
                  widget.playing),
            ),
          ),
        ),
      );
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.phase, this.value, this.color, this.playing)
      : super(repaint: phase);
  final Animation<double> phase;
  final double value;
  final Color color;
  final bool playing;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final x = size.width * value;
    final amplitude = playing ? 4.0 : 1.5;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(Offset(x, mid), Offset(size.width, mid),
        paint..color = Colors.white24);

    final path = Path()..moveTo(0, mid);
    for (var i = 0.0; i <= x; i += 3) {
      final y = mid +
          math.sin(i / 28 * math.pi * 2 - phase.value * math.pi * 2) *
              amplitude;
      path.lineTo(i, y);
    }
    canvas.drawPath(path, paint..color = color);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, mid), width: 6, height: 20),
        const Radius.circular(3),
      ),
      Paint()..color = MuzyColors.paper,
    );
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.value != value || old.color != color || old.playing != playing;
}
