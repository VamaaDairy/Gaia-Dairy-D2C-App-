import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/screens/offer_screen.dart';
import 'package:gaia_shop/store/cart.dart';
import 'package:gaia_shop/store/catalog.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/store/quote.dart';
import 'package:gaia_shop/theme.dart';
import 'package:gaia_shop/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _p(String sku, String cat, double price) => {
      'sku': sku, 'name': 'P $sku', 'category': cat, 'subCategory': cat, 'size': '1 kg', 'mrp': price, 'price': price, 'description': null, 'image': null,
    };

final _catalog = {
  'shop': {'deliveryFee': 20, 'freeDeliveryAbove': 300},
  'categories': [],
  'products': [_p('PAN', 'Paneer', 445), _p('MILK', 'Milk', 30), _p('GHEE', 'Ghee', 899)],
};
final _offers = {
  'offers': [
    {'id': 1, 'title': 'Buy 2 Paneer, get Milk free', 'badge': 'BUY 2 GET MILK', 'kind': 'free_item', 'appliesTo': 'products', 'skus': ['PAN'], 'buyQty': 2, 'freeSku': 'MILK', 'freeQty': 1},
    {'id': 2, 'title': '10% off Ghee', 'kind': 'percent', 'appliesTo': 'categories', 'categories': ['Ghee'], 'percent': 10, 'code': 'GHEE10'},
  ],
};

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues({'gaia_catalog_v1': jsonEncode(_catalog), 'gaia_offers_v1': jsonEncode(_offers)});
  return SharedPreferences.getInstance();
}

void main() {
  test('offers: which products they cover, and their ribbon text', () {
    final offers = [for (final o in _offers['offers']!) Offer.fromJson(o)];
    final pan = Product.fromJson(_p('PAN', 'Paneer', 445));
    final ghee = Product.fromJson(_p('GHEE', 'Ghee', 899));
    expect(offers[0].covers(pan), isTrue);
    expect(offers[0].covers(ghee), isFalse);
    expect(offers[1].covers(ghee), isTrue);
    expect(offers[0].tag, 'BUY 2 GET MILK');
    expect(offers[1].tag, '10% OFF');
  });

  test('the quote and an order with offers are read', () {
    final q = CartQuote.fromJson({
      'lines': [{'sku': 'GHEE', 'discount': 89.9, 'offer': '10% off Ghee'}],
      'free': [{'sku': 'MILK', 'name': 'Milk', 'qty': 1, 'worth': 30, 'offer': 'x'}],
      'subtotal': 899, 'discount': 89.9, 'itemsTotal': 809.1, 'deliveryFee': 0, 'total': 809.1, 'savings': 119.9, 'codeStatus': 'applied', 'code': 'GHEE10', 'hints': ['Add 1 more'],
    });
    expect(q.lineDiscount['GHEE'], 89.9);
    expect(q.free.single.qty, 1);
    expect(q.hints, ['Add 1 more']);
    final i = OrderItem.fromJson({'sku': 'MILK', 'name': 'Milk', 'qty': 1, 'unitPrice': 0, 'lineTotal': 0, 'free': true});
    expect(i.free, isTrue);
  });

  test('ensureQty tops up what is in the cart and keeps everything else', () async {
    final prefs = await _prefs();
    final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs), vaultProvider.overrideWithValue(TokenVault.memory())]);
    final cart = c.read(cartProvider.notifier);
    final ghee = Product.fromJson(_p('GHEE', 'Ghee', 899));
    final pan = Product.fromJson(_p('PAN', 'Paneer', 445));
    cart.add(ghee);
    cart.add(pan);
    cart.ensureQty(pan, 2);
    expect(c.read(cartProvider).qtyOf('PAN'), 2);
    expect(c.read(cartProvider).qtyOf('GHEE'), 1);
    cart.setQty('PAN', 5);
    cart.ensureQty(pan, 2); // never lowers
    expect(c.read(cartProvider).qtyOf('PAN'), 5);
  });

  testWidgets('tapping an offer adds its product in the quantity it needs, applies its code and opens the cart', (t) async {
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final prefs = await _prefs();
    final server = MockClient((r) async => r.url.path.endsWith('/cart/quote')
        ? http.Response(jsonEncode({
            'lines': [], 'free': [{'sku': 'MILK', 'name': 'P MILK', 'qty': 1, 'worth': 30, 'offer': 'Buy 2 Paneer, get Milk free'}],
            'subtotal': 890, 'discount': 0, 'itemsTotal': 890, 'deliveryFee': 0, 'total': 890, 'savings': 30, 'codeStatus': 'none', 'hints': [],
          }), 200)
        : http.Response('{}', 404));
    late WidgetRef ref;
    await t.pumpWidget(ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        vaultProvider.overrideWithValue(TokenVault.memory()),
        apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
      ],
      child: MaterialApp(
        theme: buildTheme(),
        home: Consumer(builder: (context, r, _) {
          ref = r;
          return Scaffold(body: Column(children: [
            OfferRibbon(product: r.watch(catalogProvider).bySku('PAN')!),
            TextButton(onPressed: () => claimOffer(context, r, r.read(catalogProvider).offerById(1)!), child: const Text('claim 1')),
            TextButton(onPressed: () => claimOffer(context, r, r.read(catalogProvider).offerById(2)!), child: const Text('claim 2')),
          ]));
        }),
      ),
    ));
    expect(find.text('BUY 2 GET MILK'), findsOneWidget);

    await t.tap(find.text('claim 1'));
    await t.pumpAndSettle(const Duration(milliseconds: 400));
    expect(ref.read(cartProvider).qtyOf('PAN'), 2);
    expect(find.text('Your cart'), findsOneWidget);
    expect(find.text('FREE'), findsWidgets); // the free milk from the server's quote

    Navigator.of(t.element(find.text('Your cart'))).pop();
    await t.pumpAndSettle();
    await t.tap(find.text('claim 2'));
    await t.pumpAndSettle(const Duration(milliseconds: 400));
    expect(ref.read(cartProvider).qtyOf('GHEE'), 1);
    expect(ref.read(cartProvider).qtyOf('PAN'), 2); // what was there stays
    expect(ref.read(couponProvider), 'GHEE10');
  });
}
