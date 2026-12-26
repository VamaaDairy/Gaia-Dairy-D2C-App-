import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/gaia_map.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/payments.dart';
import 'package:gaia_shop/screens/order_screen.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _order({String status = 'confirmed', bool rider = true, double? tip}) => {
      'orderNo': 'GS-000042', 'accessKey': 'a' * 32, 'status': status, 'statusLabel': status, 'paymentMethod': 'cod', 'paymentStatus': 'pending',
      'createdAt': '2026-12-26T06:00:00Z', 'name': 'Asha', 'phone': '9876543210', 'address': 'Raipur', 'subtotal': 100, 'deliveryFee': 0, 'total': 100,
      'items': [{'sku': '1003', 'name': 'Milk', 'qty': 1, 'unitPrice': 100, 'lineTotal': 100}],
      'rider': rider ? {'name': 'Ravi Kumar', 'phone': '9000000000'} : null,
      'tip': tip, 'tipAmounts': rider && tip == null ? [10, 20, 30, 50] : null,
    };

/// The order page; [sent] collects the tips asked for. [paid]: whether an online tip goes through.
Future<List<Map<String, dynamic>>> _open(WidgetTester t, Map<String, dynamic> order, {bool paid = true, double width = 432, double scale = 1}) async {
  t.view.physicalSize = Size(width * 2.5, 3600);
  t.view.devicePixelRatio = 2.5;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final sent = <Map<String, dynamic>>[];
  http.Response json(Object o, [int s = 200]) => http.Response(jsonEncode(o), s, headers: {'content-type': 'application/json; charset=utf-8'});
  final server = MockClient((req) async {
    final p = req.url.path;
    if (p.endsWith('/tip')) {
      final b = jsonDecode(req.body) as Map<String, dynamic>;
      sent.add(b);
      return json({'accessKey': 'ak', 'mode': 'test'}, 201);
    }
    if (p.endsWith('/tip/check')) return json({'order': _order(tip: paid ? (sent.last['amount'] as num).toDouble() : null)});
    if (p.endsWith('/wallet')) return json({'balance': 500, 'entries': <Object>[]});
    if (p.contains('/orders/')) return json(order);
    return json({'enabled': false});
  });
  await t.pumpWidget(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      vaultProvider.overrideWithValue(TokenVault.memory({TokenVault.customer: 'c' * 64})),
      apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
      checkoutProvider.overrideWithValue((_, __) async => paid ? 'success' : 'cancelled'),
    ],
    child: MaterialApp(theme: buildTheme(), home: OrderScreen(order: Order.fromJson(order))),
  ));
  await t.pumpAndSettle();
  return sent;
}

void main() {
  testWidgets('no tip before a delivery partner is assigned', (t) async {
    await _open(t, _order(status: 'placed', rider: false));
    expect(find.textContaining('Say thank you'), findsNothing);
  });

  testWidgets('a kind word and the amounts once one is; paid online, never from the wallet, then a thank-you', (t) async {
    final sent = await _open(t, _order());
    expect(find.textContaining('Say thank you to Ravi'), findsOneWidget);
    expect(find.textContaining('Pay ₹'), findsNothing); // nothing is chosen for them
    await t.tap(find.text('₹20'));
    await t.pump();
    expect(find.textContaining('wallet'), findsNothing);
    await t.tap(find.text('Pay ₹20 tip'));
    await t.pumpAndSettle();
    expect(sent, [{'amount': 20}]);
    expect(find.text('Thank you for your kindness!'), findsOneWidget);
    expect(find.textContaining('₹20 tip goes to Ravi'), findsOneWidget);
    expect(find.textContaining('Say thank you'), findsNothing);
  });

  testWidgets('their own amount', (t) async {
    final sent = await _open(t, _order());
    await t.tap(find.text('Other'));
    await t.pump();
    await t.enterText(find.byType(TextField), '25');
    await t.pump();
    await t.tap(find.text('Pay ₹25 tip'));
    await t.pumpAndSettle();
    expect(sent, [{'amount': 25}]);
  });

  testWidgets('a payment that did not go through is said so, and can be tried again', (t) async {
    await _open(t, _order(), paid: false);
    await t.tap(find.text('₹10'));
    await t.pump();
    await t.tap(find.text('Pay ₹10 tip'));
    await t.pumpAndSettle();
    expect(find.textContaining('did not go through'), findsOneWidget);
    expect(find.text('Pay ₹10 tip'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text, in every state', (t) async {
    for (final o in [_order(), _order(status: 'out_for_delivery'), _order(status: 'delivered'), _order(tip: 20), _order(status: 'placed', rider: false), _order(status: 'cancelled')]) {
      await _open(t, o, width: 320, scale: 1.3);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the map shows for a confirmed order with a pin; no step circles', (t) async {
    await _open(t, _order()..addAll({'lat': 21.25, 'lng': 81.63}));
    expect(find.byType(GaiaMap), findsOneWidget);
    expect(find.text('On the way'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await _open(t, _order());
    expect(find.byType(GaiaMap), findsNothing);
  });

  testWidgets('still offered after delivery', (t) async {
    await _open(t, _order(status: 'delivered'));
    expect(find.textContaining('Say thank you to Ravi'), findsOneWidget);
  });

  testWidgets('an older server that knows no tips shows nothing', (t) async {
    await _open(t, _order()..remove('tip')..remove('tipAmounts'));
    expect(find.textContaining('Say thank you'), findsNothing);
  });
}
