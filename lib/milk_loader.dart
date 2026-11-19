import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Gaia's loading mark: a glass milk bottle in the brand's navy that turns round while the milk in it rises and falls.
/// Use it wherever a page waits for its data; small spinners stay inside buttons.
class MilkLoader extends StatefulWidget {
  const MilkLoader({super.key, this.size = 64, this.message});

  /// The bottle's height.
  final double size;

  /// A line under the bottle, e.g. "Loading your orders".
  final String? message;

  @override
  State<MilkLoader> createState() => _MilkLoaderState();
}

class _MilkLoaderState extends State<MilkLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottle = AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final t = _c.value;
        // one full turn a cycle, slow at the front and back so the bottle reads as a bottle
        final turn = Curves.easeInOutCubic.transform(t) * 2 * math.pi;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0015)
            ..rotateY(turn),
          child: CustomPaint(size: Size(widget.size * 0.56, widget.size), painter: MilkBottlePainter(t)),
        );
      },
    );
    return Semantics(
      label: widget.message ?? 'Loading',
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        RepaintBoundary(child: bottle),
        if (widget.message != null) ...[
          const SizedBox(height: 14),
          Text(widget.message!, textAlign: TextAlign.center, style: const TextStyle(color: Brand.muted, fontWeight: FontWeight.w600, fontSize: 13.5)),
        ],
      ]),
    );
  }
}

/// The bottle at moment [t] (0 to 1) of the loop: navy cap and outline, light glass, white milk with a wave on top
/// that rises and falls, a navy label band and a highlight on the glass.
class MilkBottlePainter extends CustomPainter {
  MilkBottlePainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height, cx = w / 2;
    final capH = h * 0.12, neckW = w * 0.48, neckBottom = capH + h * 0.13, bodyTop = neckBottom + h * 0.10;
    final stroke = math.max(2.0, w * 0.075);
    final r = w * 0.2;
    final bottle = Path()
      ..moveTo(cx - neckW / 2, capH)
      ..lineTo(cx - neckW / 2, neckBottom)
      // the shoulder, out to the body
      ..cubicTo(cx - neckW / 2, neckBottom + h * 0.05, 0, bodyTop - h * 0.05, 0, bodyTop + h * 0.02)
      ..lineTo(0, h - r)
      ..quadraticBezierTo(0, h, r, h)
      ..lineTo(w - r, h)
      ..quadraticBezierTo(w, h, w, h - r)
      ..lineTo(w, bodyTop + h * 0.02)
      ..cubicTo(w, bodyTop - h * 0.05, cx + neckW / 2, neckBottom + h * 0.05, cx + neckW / 2, neckBottom)
      ..lineTo(cx + neckW / 2, capH)
      ..close();

    canvas.save();
    canvas.clipPath(bottle);
    // the glass
    canvas.drawRect(Offset.zero & s, Paint()..color = Brand.accentTint);
    // the milk: between a third and four fifths full, with a gentle wave on top
    final level = 0.33 + 0.47 * (0.5 - 0.5 * math.cos(t * 2 * math.pi));
    final top = h - (h - capH) * level;
    final milk = Path()..moveTo(0, h);
    for (var i = 0; i <= 16; i++) {
      final x = w * i / 16;
      milk.lineTo(x, top + math.sin(x / w * 2 * math.pi + t * 4 * math.pi) * h * 0.022);
    }
    milk
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(milk, Paint()..color = Colors.white);
    // the label band
    final bandTop = bodyTop + (h - bodyTop) * 0.34;
    canvas.drawRect(Rect.fromLTWH(0, bandTop, w, (h - bodyTop) * 0.22), Paint()..color = Brand.accent);
    canvas.drawRect(Rect.fromLTWH(0, bandTop + (h - bodyTop) * 0.095, w, math.max(1, h * 0.012)), Paint()..color = Brand.page);
    canvas.restore();

    // the outline
    canvas.drawPath(
      bottle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeJoin = StrokeJoin.round
        ..color = Brand.accent,
    );
    // the cap
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(cx - neckW * 0.66, 0, neckW * 1.32, capH + stroke / 2), Radius.circular(w * 0.09)),
      Paint()..color = Brand.accent,
    );
    // a highlight on the glass
    canvas.drawLine(
      Offset(w * 0.22, bodyTop + h * 0.07),
      Offset(w * 0.22, bandTop - h * 0.04),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..strokeWidth = w * 0.07
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(MilkBottlePainter old) => old.t != t;
}
