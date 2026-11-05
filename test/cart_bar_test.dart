import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:gaia_shop/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _paneer = Product(sku: '1005', name: 'Gaia Malai Paneer', category: 'Paneer', subCategory: '', mrp: 100, price: 100, size: '200 g');

void main() {
  testWidgets('a product near the bottom stays in view above the View cart bar after Add to cart', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final screenH = 2340 / 3;
    await t.pumpWidget(ProviderScope(
      overrides: [prefsProvider.overrideWithValue(prefs), vaultProvider.overrideWithValue(TokenVault.memory())],
      child: MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          // the button starts 20 px above the bottom: the bar will cover it
          body: ListView(children: [SizedBox(height: screenH - 60), Align(alignment: Alignment.centerLeft, child: AddButton(product: _paneer)), const SizedBox(height: 800)]),
          // as the app has it (home_screen / product_screen): the bar in a shrink-wrapping column
          bottomNavigationBar: const Column(mainAxisSize: MainAxisSize.min, children: [CartBar()]),
        ),
      ),
    ));
    expect(find.byType(CartBar), findsOneWidget);
    await t.tap(find.text('Add to Cart'));
    await t.pumpAndSettle();

    final bar = t.getRect(find.byType(Material).last); // the bar's own surface
    final button = t.getRect(find.byType(AddButton));
    expect(find.text('View cart'), findsOneWidget);
    expect(button.bottom, lessThanOrEqualTo(t.getTopLeft(find.text('View cart')).dy - 8), reason: 'button $button, bar $bar');
    expect(button.top, greaterThan(0));
  });

  testWidgets('a product already in view does not move', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(ProviderScope(
      overrides: [prefsProvider.overrideWithValue(prefs), vaultProvider.overrideWithValue(TokenVault.memory())],
      child: MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: ListView(children: [const SizedBox(height: 100), Align(alignment: Alignment.centerLeft, child: AddButton(product: _paneer)), const SizedBox(height: 2000)]),
          // as the app has it (home_screen / product_screen): the bar in a shrink-wrapping column
          bottomNavigationBar: const Column(mainAxisSize: MainAxisSize.min, children: [CartBar()]),
        ),
      ),
    ));
    final before = t.getRect(find.byType(AddButton)).top;
    await t.tap(find.text('Add to Cart'));
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(AddButton)).top, before);
  });
}
