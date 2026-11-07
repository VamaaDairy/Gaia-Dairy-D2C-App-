import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/store/cart.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:gaia_shop/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _j(String sku, {bool? available}) => {
      'sku': sku, 'name': 'P $sku', 'category': 'Milk', 'subCategory': 'Milk', 'size': '500 ml', 'mrp': 30, 'price': 30,
      'description': null, 'image': null, if (available != null) 'available': available,
    };

void main() {
  test('available: missing (older server) means on sale; false means out of stock', () {
    expect(Product.fromJson(_j('1')).available, isTrue);
    expect(Product.fromJson(_j('2', available: true)).available, isTrue);
    expect(Product.fromJson(_j('3', available: false)).available, isFalse);
  });

  test('the cart never takes an out-of-stock product, and drops one that goes out of stock', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs), vaultProvider.overrideWithValue(TokenVault.memory())]);
    final cart = c.read(cartProvider.notifier);
    cart.add(Product.fromJson(_j('3', available: false)));
    expect(c.read(cartProvider).count, 0);
    final milk = Product.fromJson(_j('1'));
    cart.add(milk);
    expect(c.read(cartProvider).count, 1);
    cart.syncWith([Product.fromJson(_j('1', available: false))]);
    expect(c.read(cartProvider).count, 0);
  });

  testWidgets('an out-of-stock product shows Out of stock instead of Add to cart', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(ProviderScope(
      overrides: [prefsProvider.overrideWithValue(prefs), vaultProvider.overrideWithValue(TokenVault.memory())],
      child: MaterialApp(theme: buildTheme(), home: Scaffold(body: Column(children: [
        AddButton(product: Product.fromJson(_j('3', available: false))),
        SubscribeLink(product: Product.fromJson(_j('3', available: false))),
      ]))),
    ));
    expect(find.text('Out of stock'), findsOneWidget);
    expect(find.text('Add to Cart'), findsNothing);
    expect(find.text('Subscribe'), findsNothing);
  });
}
