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
    _p('1016', 'Gaia Dahi Bucket', '15 kg', 1200, cat: 'Dahi'),
    _p('1015', 'Gaia Dahi Pouch', '5 kg', 380, cat: 'Dahi'),
    _p('1012', 'Gaia Dahi Pouch', '200 g', 20, cat: 'Dahi'),
    _p('1047', 'Gaia Dahi Bucket', '5 kg', 430, cat: 'Dahi'),
    _p('1011', 'Gaia Dahi Cup', '200 g', 25, cat: 'Dahi'),
    _p('1014', 'Gaia Dahi Pouch', '1 kg', 85, cat: 'Dahi'),
    _p('1017', 'Gaia Lychee Dahi', '90 g', 30, cat: 'Dahi'),
    _p('1020', 'Gaia Kadhi Dahi Pouch', '200 g', 16, cat: 'Dahi'),
    _p('1022', 'Gaia Kadhi Dahi Bucket', '15 kg', 1050, cat: 'Dahi'),
    _p('1021', 'Gaia Kadhi Dahi Pouch', '5 kg', 290, cat: 'Dahi'),
    _p('1013', 'Gaia Dahi Pouch', '400 g', 40, cat: 'Dahi'),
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

  test('Dahi: pouches and buckets in one row, the cup left out; the chips show only the size', () {
    final all = Catalog.fromJson(_catalog).products;
    final dahi = sizesOf(all.firstWhere((p) => p.sku == '1012'), all);
    expect(dahi.map((p) => p.sku), ['1012', '1013', '1014', '1015', '1047', '1016']);
    expect(dahi.map((p) => sizeLabel(p, dahi)), ['200 g', '400 g', '1 kg', '5 kg', '5 kg', '15 kg']);
    expect(sizesOf(all.firstWhere((p) => p.sku == '1016'), all).map((p) => p.sku), dahi.map((p) => p.sku)); // the same row from a bucket
    expect(sizesOf(all.firstWhere((p) => p.sku == '1011'), all), isEmpty); // the cup shows no sizes
    final kadhi = sizesOf(all.firstWhere((p) => p.sku == '1020'), all);
    expect(kadhi.map((p) => sizeLabel(p, kadhi)), ['200 g', '5 kg', '15 kg']);
    expect(sizesOf(all.firstWhere((p) => p.sku == '1017'), all), isEmpty); // Lychee Dahi has one size
  });

  test('other products that mix packs still say which pack', () {
    final ghee = Catalog.fromJson({
      ..._catalog,
      'products': [_p('1029', 'Gaia Cow Ghee Jar', '1 Ltr', 900, cat: 'Ghee'), _p('1030', 'Gaia Cow Ghee Ceka Pack', '1 Ltr', 850, cat: 'Ghee')],
    }).products;
    final sizes = sizesOf(ghee.first, ghee);
    expect(sizes.map((p) => sizeLabel(p, sizes)), ['1 Ltr Jar', '1 Ltr Ceka Pack']);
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
