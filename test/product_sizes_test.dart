import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/screens/product_screen.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _p(String sku, String name, String? size, num price, {String cat = 'Paneer'}) =>
    {'sku': sku, 'name': name, 'category': cat, 'subCategory': '', 'size': size, 'mrp': price, 'price': price, 'description': null, 'image': null};

final _catalog = {
  'shop': {'deliveryFee': 0, 'freeDeliveryAbove': 0},
  'categories': [
    {'name': 'Paneer', 'count': 3},
    {'name': 'Ghee', 'count': 2},
  ],
  'products': [
    // deliberately out of order
    _p('1007', 'Gaia Malai Paneer', '1 kg', 445),
    _p('1005', 'Gaia Malai Paneer', '200 g', 100),
    _p('1006', 'Gaia Malai Paneer', '500 g', 230),
    _p('1029', 'Gaia Cow Ghee Jar', '200 ml', 189, cat: 'Ghee'),
    _p('1033', 'Gaia Premium Ghee Tin', '15 kg', 13000, cat: 'Ghee'),
  ],
};

void main() {
  test('pack sizes read as grams / millilitres', () {
    expect(packAmount('200 g'), 200);
    expect(packAmount('1 kg'), 1000);
    expect(packAmount('500 ml'), 500);
    expect(packAmount('1 Ltr'), 1000);
    expect(packAmount('5 Ltr'), 5000);
    expect(packAmount('6 x 80 g'), 480);
    expect(packAmount('80g'), 80);
    expect(packAmount(null), isNull);
    expect(packAmount('Tray'), isNull);
  });

  test('sizes of a product: same name and category, smallest first; one size -> none', () {
    final all = Catalog.fromJson(_catalog).products;
    final paneer = all.firstWhere((p) => p.sku == '1007');
    expect(sizesOf(paneer, all).map((p) => p.size), ['200 g', '500 g', '1 kg']);
    expect(sizesOf(all.firstWhere((p) => p.sku == '1029'), all), isEmpty); // the tin is another product
  });

  testWidgets('the product page shows the sizes and switches to the one tapped', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'gaia_catalog_v1': jsonEncode(_catalog)});
    final prefs = await SharedPreferences.getInstance();
    final paneer200 = Catalog.fromJson(_catalog).products.firstWhere((p) => p.sku == '1005');
    await t.pumpWidget(ProviderScope(
      overrides: [prefsProvider.overrideWithValue(prefs), vaultProvider.overrideWithValue(TokenVault.memory())],
      child: MaterialApp(theme: buildTheme(), home: ProductScreen(product: paneer200)),
    ));
    await t.pump();
    for (final s in ['200 g', '500 g', '1 kg']) {
      expect(find.widgetWithText(ChoiceChip, s), findsOneWidget);
    }
    expect(find.text('₹100'), findsWidgets);
    await t.tap(find.widgetWithText(ChoiceChip, '1 kg'));
    await t.pumpAndSettle();
    expect(find.text('₹445'), findsWidgets);
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '1 kg')).selected, isTrue);
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '200 g')).selected, isFalse);
  });
}
