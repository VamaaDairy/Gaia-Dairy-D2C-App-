// Orders are paid online or from the Gaia wallet: cash on delivery is nowhere to be chosen.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/payments.dart';
import 'package:gaia_shop/screens/checkout_screen.dart';
import 'package:gaia_shop/screens/order_screen.dart';
import 'package:gaia_shop/store/cart.dart';
import 'package:gaia_shop/store/catalog.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _milk = Product(sku: 'M1', name: 'Gaia Milk', category: 'Milk', subCategory: '', mrp: 25, price: 25);

Map<String, dynamic> _order({String status = 'awaiting_payment', String method = 'online', String pay = 'pending', num total = 25}) => {
      'orderNo': 'GS-000050', 'accessKey': 'a' * 32, 'status': status, 'statusLabel': status, 'paymentMethod': method, 'paymentStatus': pay,
      'createdAt': '2026-12-28T10:00:00.000Z', 'name': 'Asha Verma', 'phone': '9876543210', 'address': '12, Shankar Nagar, Raipur',
      'subtotal': 25, 'deliveryFee': 0, 'total': total,
      'items': [{'sku': 'M1', 'name': 'Gaia Milk', 'qty': 1, 'unitPrice': 25, 'lineTotal': 25}],
    };

final _posts = <String>[];
Map<String, dynamic>? _placed;

Future<void> _show(WidgetTester t, {Widget? screen, bool online = true, num wallet = 0, num total = 25, bool noPrices = false, Map<String, dynamic>? order}) async {
  _posts.clear();
  _placed = null;
  SharedPreferences.setMockInitialValues({
    'gaia_customer_v1': jsonEncode({'name': 'Asha Verma', 'phone': '9876543210', 'address': '12, Shankar Nagar, Raipur, Chhattisgarh', 'pincode': '492001', 'lat': 21.25, 'lng': 81.63}),
  });
  final prefs = await SharedPreferences.getInstance();
  final server = MockClient((req) async {
    final p = req.url.path.replaceFirst('/api/shop', '');
    if (req.method == 'POST') _posts.add(p);
    if (p == '/orders' && req.method == 'POST') _placed = jsonDecode(req.body) as Map<String, dynamic>;
    final Object o = switch (p) {
      '/catalog' => {'shop': {'deliveryFee': 0, 'freeDeliveryAbove': 0, 'paymentMethods': ['cod', if (online) 'online']}, 'categories': [], 'products': [{'sku': 'M1', 'name': 'Gaia Milk', 'category': 'Milk', 'mrp': 25, 'price': 25}]},
      '/customer/addresses' => {'addresses': [{'id': 1, 'label': 'Home', 'houseNo': '12', 'street': 'Shankar Nagar', 'address': '12, Shankar Nagar, Raipur, Chhattisgarh', 'pincode': '492001', 'lat': 21.25, 'lng': 81.63, 'isDefault': true}]},
      '/area' => {'ok': true},
      '/wallet' => {'balance': wallet, 'entries': []},
      '/cart/quote' => noPrices ? <String, dynamic>{} : {'subtotal': 25, 'discount': 25 - total, 'itemsTotal': total, 'deliveryFee': 0, 'total': total, 'savings': 25 - total, 'lines': [], 'free': [], 'offers': []},
      '/orders' => _order(status: total == 0 ? 'placed' : 'awaiting_payment', method: total == 0 ? 'cod' : 'online', total: total),
      _ => p.endsWith('/pay') ? {'accessKey': 'AK', 'mode': 'test'} : p.startsWith('/orders/') ? (order ?? _order()) : <String, dynamic>{},
    };
    return http.Response(jsonEncode(o), 200, headers: {'content-type': 'application/json; charset=utf-8'});
  });
  t.view.physicalSize = const Size(1800, 6000);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    vaultProvider.overrideWithValue(TokenVault.memory({TokenVault.customer: 'c' * 64})),
    apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
    checkoutProvider.overrideWithValue((_, __) async => 'cancelled'),
  ]);
  addTearDown(c.dispose);
  await t.runAsync(() => c.read(catalogProvider.notifier).load()); // as the home screen does
  c.read(cartProvider.notifier).add(_milk);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: MaterialApp(theme: buildTheme(), home: screen ?? const CheckoutScreen())));
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

FilledButton _button(WidgetTester t) => t.widget<FilledButton>(find.byType(FilledButton).last);

void main() {
  testWidgets('online is chosen by itself; not paid: only "pay now" is offered, not cash', (t) async {
    await _show(t);
    expect(find.text('Pay online'), findsOneWidget);
    expect(find.textContaining(RegExp('cash', caseSensitive: false)), findsNothing);
    await t.tap(find.text('Pay ₹25'));
    await _settle(t);
    expect(_placed!['paymentMethod'], 'online');
    expect(find.text('Payment pending'), findsOneWidget);
    expect(find.text('Pay ₹25 now'), findsOneWidget);
    expect(find.textContaining(RegExp('cash', caseSensitive: false)), findsNothing);
    await t.tap(find.text('Pay ₹25 now'));
    await _settle(t);
    expect(find.text('The payment did not go through. Please try again.'), findsOneWidget);
    expect(_posts.where((p) => p.endsWith('/cash')), isEmpty);
  });

  testWidgets('the wallet can be chosen, and online again', (t) async {
    await _show(t, wallet: 100);
    await t.tap(find.text('Pay from Gaia wallet'));
    await _settle(t);
    expect(find.text('Place order'), findsOneWidget);
    await t.tap(find.text('Pay online'));
    await _settle(t);
    expect(find.text('Pay ₹25'), findsOneWidget);
    await t.tap(find.text('Pay from Gaia wallet'));
    await _settle(t);
    await t.tap(find.text('Place order'));
    await _settle(t);
    expect(_placed!['paymentMethod'], 'wallet');
  });

  testWidgets('no online payment and too little in the wallet: says so, and no order can be placed', (t) async {
    await _show(t, online: false, wallet: 10);
    expect(find.textContaining('Online payment is not available right now'), findsOneWidget);
    expect(_button(t).onPressed, isNull);
  });

  testWidgets('no online payment, but enough in the wallet: the wallet pays', (t) async {
    await _show(t, online: false, wallet: 100);
    expect(_button(t).onPressed, isNull);
    await t.tap(find.text('Pay from Gaia wallet'));
    await _settle(t);
    await t.tap(find.text('Place order'));
    await _settle(t);
    expect(_placed!['paymentMethod'], 'wallet');
  });

  testWidgets('an offer makes it free: placed at once with nothing to pay', (t) async {
    await _show(t, total: 0);
    expect(find.text('Nothing to pay for this order'), findsOneWidget);
    expect(find.text('Pay online'), findsNothing);
    await t.tap(find.text('Place order'));
    await _settle(t);
    expect(_placed!['paymentMethod'], 'cod');
    expect(_posts.where((p) => p.endsWith('/pay')), isEmpty);
    expect(find.text('Nothing to pay'), findsOneWidget);
    expect(find.textContaining(RegExp('cash', caseSensitive: false)), findsNothing);
  });

  testWidgets('a price reply without prices is not a free order', (t) async {
    await _show(t, noPrices: true);
    expect(find.text('Nothing to pay for this order'), findsNothing);
    await t.tap(find.descendant(of: find.byType(FilledButton), matching: find.textContaining('Pay ₹')));
    await _settle(t);
    expect(_placed!['paymentMethod'], 'online');
  });

  testWidgets('an older cash order still says so', (t) async {
    final o = _order(status: 'placed', method: 'cod');
    await _show(t, screen: OrderScreen(order: Order.fromJson(o)), order: o);
    expect(find.text('Pay in cash on delivery'), findsOneWidget);
  });
}
