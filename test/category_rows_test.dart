import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/screens/home_screen.dart';
import 'package:gaia_shop/theme.dart';
import 'package:gaia_shop/widgets.dart';

void main() {
  const names = ['Milk', 'Plain Dahi', 'Kadhi Dahi', 'Paneer', 'Low Fat Paneer', 'Ghee', 'Khowa', 'Lassi', 'Masala Chaas', 'Peda', 'Shahi Rabdi', 'Shrikhand 6 pc'];
  List<MenuCategory> cats(int n) => [for (final x in names.take(n)) MenuCategory.fromJson({'name': x, 'count': 1})];
  Future<void> show(WidgetTester t, double width, int n, {ValueChanged<String>? onOpen}) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: CategoryGrid(categories: cats(n), onOpen: onOpen ?? (_) {})))));
  }

  for (final width in [320.0, 360.0, 412.0, 800.0]) {
    testWidgets('all twelve categories are in view, big, on a ${width.toInt()} wide screen', (t) async {
      await show(t, width, 12);
      for (final n in names) {
        final r = t.getRect(find.text(n));
        expect(r.left >= 0 && r.right <= width, true, reason: n);
      }
      expect(t.getSize(find.byType(AspectRatio).first).width, greaterThan(width == 320 ? 66 : 74));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a short list is three across, with bigger photos', (t) async {
    await show(t, 360, 6);
    expect(t.getCenter(find.text('Milk')).dy < t.getCenter(find.text('Paneer')).dy, true);
    expect(t.getSize(find.byType(AspectRatio).first).width, greaterThan(100));
  });

  testWidgets('a tap opens that category', (t) async {
    String? got;
    await show(t, 360, 12, onOpen: (n) => got = n);
    await t.tap(find.text('Ghee'));
    await t.pump(const Duration(seconds: 1));
    expect(got, 'Ghee');
  });

  testWidgets('pressed, the tile and the circle are the same blue, with no cream between', (t) async {
    await show(t, 360, 12);
    Color circle() => ((t.widget<AnimatedContainer>(find.descendant(of: find.byType(CategoryPhoto).first, matching: find.byType(AnimatedContainer))).decoration!) as BoxDecoration).color!;
    expect(circle(), Brand.disc);
    final g = await t.startGesture(t.getCenter(find.text('Milk')));
    await t.pump(const Duration(milliseconds: 300));
    expect(circle(), Brand.accent);
    await g.up();
    await t.pump(const Duration(seconds: 1));
    expect(circle(), Brand.disc);
  });
}
