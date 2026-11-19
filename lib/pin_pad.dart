import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// The dots that show how many PIN digits are in. [error] turns them red.
class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.filled, this.length = 5, this.error = false});

  final int filled;
  final int length;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (var i = 0; i < length; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          margin: const EdgeInsets.symmetric(horizontal: 9),
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < filled ? (error ? Brand.danger : Brand.accent) : Colors.transparent,
            border: Border.all(color: error ? Brand.danger : i < filled ? Brand.accent : Brand.line, width: 2),
          ),
        ),
    ]);
  }
}

/// One circle per digit of an SMS code: the typed digit shows inside its circle, the next one to fill is ringed.
/// [error] turns them red.
class CodeCircles extends StatelessWidget {
  const CodeCircles({super.key, required this.value, this.length = 6, this.error = false});

  final String value;
  final int length;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // as big as fits: 6 circles with gaps across the width, never larger than 52
      final size = ((c.maxWidth - (length - 1) * 10) / length).clamp(36.0, 52.0);
      return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            margin: EdgeInsets.only(right: i == length - 1 ? 0 : 10),
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < value.length ? (error ? Brand.danger.withValues(alpha: 0.08) : Brand.accentTint) : Brand.page,
              border: Border.all(
                color: error ? Brand.danger : i < value.length || i == value.length ? Brand.accent : Brand.line,
                width: i == value.length && !error ? 2.5 : 2,
              ),
            ),
            child: Text(i < value.length ? value[i] : '',
                style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w800, color: error ? Brand.danger : Brand.ink)),
          ),
      ]);
    });
  }
}

/// Our own on-screen number pad for choosing a PIN: always on screen (no system keyboard to pop up and
/// cover the page), big thumb-sized keys, a tick of haptic feedback on each press.
class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.value, required this.onChanged, this.length = 5, this.enabled = true});

  final String value;
  final ValueChanged<String> onChanged;
  final int length;
  final bool enabled;

  void _digit(String d) {
    if (!enabled || value.length >= length) return;
    HapticFeedback.selectionClick();
    onChanged(value + d);
  }

  void _back() {
    if (!enabled || value.isEmpty) return;
    HapticFeedback.selectionClick();
    onChanged(value.substring(0, value.length - 1));
  }

  Widget _key(double height, Widget child, VoidCallback? onTap, {VoidCallback? onLongPress}) {
    return Expanded(
      child: Padding(
        padding: EdgeInsets.all(height < 56 ? 4 : 5),
        child: Material(
          color: onTap == null ? Colors.transparent : Brand.page,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: onTap == null ? BorderSide.none : const BorderSide(color: Brand.line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            onLongPress: onLongPress,
            child: SizedBox(height: height, child: Center(child: child)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // thumb-sized on a normal phone, shorter on a small one so the number above the pad stays in view
    final h = (MediaQuery.sizeOf(context).height * 0.075).clamp(44.0, 62.0);
    Widget num(String d) => _key(h, Text(d, style: TextStyle(fontSize: h < 56 ? 22 : 26, fontWeight: FontWeight.w700)), () => _digit(d));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (final row in const [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9'],
      ])
        Row(children: [for (final d in row) num(d)]),
      Row(children: [
        _key(h, const SizedBox.shrink(), null),
        num('0'),
        _key(h, const Icon(Icons.backspace_outlined, size: 26), value.isEmpty ? null : _back, onLongPress: () => onChanged('')),
      ]),
    ]);
  }
}
