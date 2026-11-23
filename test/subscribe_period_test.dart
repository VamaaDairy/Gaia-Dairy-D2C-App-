import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/screens/subscribe_screen.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _milk = Product(sku: 'M1', name: 'Gaia Milk', category: 'Milk', subCategory: '', mrp: 25, price: 25, size: '500 ml');

Future<void> _show(WidgetTester t, Map<String, dynamic> autopay) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final server = MockClient((req) async => req.url.path.endsWith('/autopay') ? http.Response(jsonEncode(autopay), 200) : http.Response('{}', 200));
  t.view.physicalSize = const Size(1800, 6000); // wide: the test font draws every letter as a square
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      vaultProvider.overrideWithValue(TokenVault.memory({TokenVault.customer: 'c' * 64})),
      apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
    ],
    child: MaterialApp(theme: buildTheme(), home: SubscribeScreen(product: _milk)),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('on autopay: pick how long to pay for; daily milk for 4 weeks is 28 deliveries', (t) async {
    await _show(t, {'state': 'active', 'required': true, 'available': true, 'kind': 'upi', 'period': {'unit': 'month', 'len': 1}, 'charges': [], 'unpaid': 0});
    expect(find.text('Pay for'), findsOneWidget);
    expect(find.text('Pick a date'), findsOneWidget);
    await t.tap(find.text('4 weeks'));
    await t.pump();
    expect(find.textContaining('28 deliveries paid at once by autopay, then again every 4 weeks'), findsOneWidget);
    expect(find.text('≈ ₹700'), findsOneWidget);
    await t.tap(find.text('3 months'));
    await t.pump();
    expect(find.textContaining('then again every 3 months'), findsOneWidget);
  });

  testWidgets('autopay not set up yet: the period is chosen here and the button sets up autopay', (t) async {
    await _show(t, {'state': 'none', 'required': true, 'available': true, 'period': {'unit': 'month', 'len': 1}, 'charges': [], 'unpaid': 0});
    expect(find.text('Pay for'), findsOneWidget);
    expect(find.text('SUBSCRIBE WITH AUTOPAY'), findsOneWidget);
  });

  testWidgets('autopay already on: confirm', (t) async {
    await _show(t, {'state': 'active', 'required': true, 'available': true, 'kind': 'upi', 'charges': [], 'unpaid': 0});
    expect(find.text('CONFIRM SUBSCRIPTION'), findsOneWidget);
  });

  testWidgets('paying cash: no period to pick', (t) async {
    await _show(t, {'state': 'none', 'required': false, 'available': true, 'charges': [], 'unpaid': 0});
    expect(find.text('Pay for'), findsNothing);
    expect(find.textContaining('Pay in cash on delivery'), findsOneWidget);
  });
}
