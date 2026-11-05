import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/screens/products_screen.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _p(String sku, String name, String size, String cat) =>
    {'sku': sku, 'name': name, 'category': cat, 'subCategory': cat, 'size': size, 'mrp': 100, 'price': 100, 'description': null, 'image': null};

final _catalog = {
  'shop': {'deliveryFee': 0, 'freeDeliveryAbove': 0},
  'categories': [
    {'name': 'Dahi', 'count': 3},
    {'name': 'Ghee', 'count': 3},
    {'name': 'Paneer', 'count': 1},
  ],
  'products': [
    _p('1012', 'Gaia Dahi Pouch', '200 g', 'Dahi'),
    _p('1020', 'Gaia Kadhi Dahi Pouch', '200 g', 'Dahi'),
    _p('1016', 'Gaia Dahi Bucket', '15 kg', 'Dahi'),
    _p('1029', 'Gaia Premium Desi Ghee', '200 ml', 'Ghee'),
    _p('1039', 'Gaia Cow Ghee Jar', '200 ml', 'Ghee'),
    _p('1038', 'Gaia Ghee Ceka Pack', '1 Ltr', 'Ghee'),
    _p('1005', 'Gaia Malai Paneer', '200 g', 'Paneer'),
  ],
};

Future<void> _show(WidgetTester t, String category) async {
  // wide: the test font draws every letter as a wide block, so phone-width cards would overflow here
  // (with the app's real fonts they fit - checked in rendered screenshots)
  t.view.physicalSize = const Size(2400, 6000);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'gaia_catalog_v1': jsonEncode(_catalog)});
  final prefs = await SharedPreferences.getInstance();
  await t.pumpWidget(ProviderScope(
    overrides: [prefsProvider.overrideWithValue(prefs), vaultProvider.overrideWithValue(TokenVault.memory())],
    child: MaterialApp(theme: buildTheme(), home: Scaffold(body: ProductsScreen(category: category, onCategory: (_) {}, onRetry: () async {}))),
  ));
  await t.pump();
}

double _x(WidgetTester t, String text) => t.getTopLeft(find.text(text)).dx;

void main() {
  testWidgets('Dahi: Dahi on the left, Kadhi Dahi on the right', (t) async {
    await _show(t, 'Dahi');
    expect(find.text('Kadhi Dahi'), findsOneWidget);
    final right = _x(t, 'Kadhi Dahi');
    expect(_x(t, 'Gaia Kadhi Dahi Pouch'), right);
    expect(_x(t, 'Gaia Dahi Pouch'), lessThan(right));
    expect(_x(t, 'Gaia Dahi Bucket'), lessThan(right));
    expect(find.byType(ChoiceChip), findsNothing); // no filters for Dahi
  });

  testWidgets('Ghee: Desi | Cow columns, and All / Cow / Desi filters', (t) async {
    await _show(t, 'Ghee');
    final right = _x(t, 'Cow Ghee');
    expect(_x(t, 'Gaia Cow Ghee Jar'), right);
    expect(_x(t, 'Gaia Premium Desi Ghee'), lessThan(right));
    expect(_x(t, 'Gaia Ghee Ceka Pack'), lessThan(right)); // the desi ceka pack is desi

    await t.tap(find.widgetWithText(ChoiceChip, 'Cow'));
    await t.pump();
    expect(find.text('Gaia Cow Ghee Jar'), findsOneWidget);
    expect(find.text('Gaia Premium Desi Ghee'), findsNothing);
    expect(find.text('Gaia Ghee Ceka Pack'), findsNothing);

    await t.tap(find.widgetWithText(ChoiceChip, 'Desi'));
    await t.pump();
    expect(find.text('Gaia Cow Ghee Jar'), findsNothing);
    expect(find.text('Gaia Premium Desi Ghee'), findsOneWidget);
    expect(find.text('Gaia Ghee Ceka Pack'), findsOneWidget);

    await t.tap(find.widgetWithText(ChoiceChip, 'All'));
    await t.pump();
    expect(find.text('Gaia Cow Ghee Jar'), findsOneWidget);
    expect(find.text('Gaia Premium Desi Ghee'), findsOneWidget);
  });

  testWidgets('other categories keep the usual grid', (t) async {
    await _show(t, 'Paneer');
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
  });
}
