import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Gaia's loading mark: a tall, clear glass milk bottle full of milk, no cap, spinning flat and fast like the bottle in
/// truth or dare. Use it wherever a page waits for its data; small spinners stay inside buttons.
class MilkLoader extends StatefulWidget {
  const MilkLoader({super.key, this.size = 64, this.message});

  /// The bottle's length. The loader takes a square this size, so it spins without moving anything around it.
  final double size;

  /// A line under the bottle, e.g. "Loading your orders".
  final String? message;

  @override
  State<MilkLoader> createState() => _MilkLoaderState();
}

class _MilkLoaderState extends State<MilkLoader> with SingleTickerProviderStateMixin {
  // a full turn every 0.6 s: a quick, steady spin
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.message ?? 'Loading',
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox.square(
          dimension: widget.size,
          // the bottle is drawn once; only its turn changes
          child: RotationTransition(turns: _c, child: const RepaintBoundary(child: CustomPaint(painter: MilkBottlePainter()))),
        ),
        if (widget.message != null) ...[
          const SizedBox(height: 14),
          Text(widget.message!, textAlign: TextAlign.center, style: const TextStyle(color: Brand.muted, fontWeight: FontWeight.w600, fontSize: 13.5)),
        ],
      ]),
    );
  }
}

/// A classic tall glass milk bottle, upright in the middle of the square, all clear glass (no cap, just the glass rim
/// at the mouth): a cool edge and shine, and white milk up to the shoulders, shaded so the bottle reads round.
class MilkBottlePainter extends CustomPainter {
  const MilkBottlePainter();

  @override
  void paint(Canvas canvas, Size s) {
    final h = s.height * 0.96, w = h * 0.34; // tall and slim
    canvas.save();
    canvas.translate((s.width - w) / 2, (s.height - h) / 2);

    // no cap: the bottle starts at the glass rim of its mouth
    const capH = 0.0;
    final lipH = h * 0.05, neckBottom = h * 0.28, bodyTop = h * 0.44;
    final cx = w / 2, neckW = w * 0.56, lipW = w * 0.68, r = w * 0.17;
    final glass = Path()
      ..moveTo(cx - lipW / 2, capH)
      ..lineTo(cx - lipW / 2, capH + lipH)
      ..lineTo(cx - neckW / 2, capH + lipH + h * 0.012)
      ..lineTo(cx - neckW / 2 - w * 0.02, neckBottom)
      // the shoulder, out to the body
      ..cubicTo(cx - neckW / 2 - w * 0.03, neckBottom + h * 0.09, 0, bodyTop - h * 0.07, 0, bodyTop)
      ..lineTo(0, h - r)
      ..quadraticBezierTo(0, h, r, h)
      ..lineTo(w - r, h)
      ..quadraticBezierTo(w, h, w, h - r)
      ..lineTo(w, bodyTop)
      ..cubicTo(w, bodyTop - h * 0.07, cx + neckW / 2 + w * 0.03, neckBottom + h * 0.09, cx + neckW / 2 + w * 0.02, neckBottom)
      ..lineTo(cx + neckW / 2, capH + lipH + h * 0.012)
      ..lineTo(cx + lipW / 2, capH + lipH)
      ..lineTo(cx + lipW / 2, capH)
      ..close();

    // a soft shadow on the table, all round so it looks the same at every turn
    canvas.drawPath(glass, Paint()
      ..color = const Color(0x26000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.14));
    // the clear glass
    canvas.drawPath(glass, Paint()..color = Colors.white.withValues(alpha: 0.5));

    // the milk, up to the shoulders, shaded across so the bottle reads round
    final g = w * 0.075; // the glass's thickness
    final milkTop = neckBottom + (bodyTop - neckBottom) * 0.35;
    canvas.save();
    canvas.clipPath(glass);
    final milk = Rect.fromLTRB(g, milkTop, w - g, h - g);
    canvas.drawRRect(
      RRect.fromRectAndCorners(milk, bottomLeft: Radius.circular(r - g), bottomRight: Radius.circular(r - g)),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFFCFBF6), Color(0xFFE6E3D6)],
          stops: [0, 0.55, 1],
        ).createShader(milk),
    );
    // the milk's surface
    canvas.drawOval(Rect.fromLTWH(g, milkTop - h * 0.013, w - 2 * g, h * 0.026), Paint()..color = const Color(0xFFEFECE0));
    canvas.restore();

    // the glass's thickness and its cool edge, so clear glass shows on white and cream
    canvas.drawPath(glass, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = g * 1.5
      ..color = Colors.white.withValues(alpha: 0.7));
    canvas.drawPath(glass, Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = math.max(1.2, w * 0.04)
      ..color = const Color(0xFF9AA2C4));
    // shine down the empty neck and the body's edge
    final shine = Paint()
      ..color = Colors.white
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.06;
    canvas.drawLine(Offset(cx - neckW * 0.22, capH + lipH + h * 0.03), Offset(cx - neckW * 0.26, neckBottom), shine);
    canvas.drawLine(Offset(w - g * 1.6, bodyTop + h * 0.05), Offset(w - g * 1.6, h - r), shine..color = const Color(0xFFD3D7E8));

    // the rim of the mouth: a clear glass ring, its top edge drawn in
    canvas.drawLine(
      Offset(cx - lipW / 2 + w * 0.04, capH + lipH * 0.5),
      Offset(cx + lipW / 2 - w * 0.04, capH + lipH * 0.5),
      Paint()
        ..color = const Color(0xFFC3C8DC)
        ..strokeWidth = math.max(1, h * 0.01)
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(MilkBottlePainter oldDelegate) => false;
}
