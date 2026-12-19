import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/screens/my_calendar_screen.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Future<void> _show(WidgetTester t, Map<String, dynamic> autopay, {Map<String, dynamic>? pack}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final today = DateTime.now();
  final calendar = {
    'today': _ymd(today), 'firstEditableDay': _ymd(today.add(const Duration(days: 1))), 'cutoffHour': 21, 'days': [],
    'subscriptions': [{'id': 1, 'sku': 'M1', 'name': 'Gaia Milk', 'qty': 1, 'frequency': 'daily', 'startDate': _ymd(today), 'status': 'active'}],
    'pack': pack,
  };
  final server = MockClient((req) async {
    if (req.url.path.endsWith('/autopay')) return http.Response(jsonEncode(autopay), 200);
    if (req.url.path.endsWith('/subscriptions')) return http.Response(jsonEncode(calendar), 200);
    return http.Response('{}', 200);
  });
  t.view.physicalSize = const Size(1800, 6000);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      vaultProvider.overrideWithValue(TokenVault.memory({TokenVault.customer: 'c' * 64})),
      apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
    ],
    child: MaterialApp(theme: buildTheme(), home: const MyCalendarScreen()),
  ));
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('nothing paid yet: Pay to start the deliveries', (t) async {
    await _show(t, {'state': 'none', 'required': true, 'available': true, 'charges': [], 'unpaid': 0});
    expect(find.text('Pay to start your deliveries'), findsOneWidget);
  });

  testWidgets('with paid deliveries: the payment line, no set-up prompt', (t) async {
    await _show(t, {'state': 'active', 'required': true, 'available': true, 'kind': 'upi', 'charges': [], 'unpaid': 0},
        pack: {'daysLeft': 12, 'open': null, 'unpaid': false, 'period': {'unit': 'month', 'len': 1}});
    expect(find.text('12'), findsWidgets);
    expect(find.text('Deliveries left'), findsOneWidget);
    expect(find.text('Pay to start your deliveries'), findsNothing);
  });
}
