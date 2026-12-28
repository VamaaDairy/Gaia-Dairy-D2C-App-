import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/screens/autopay_screen.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _show(WidgetTester t, Map<String, dynamic> autopay, {List<Map<String, dynamic>> subs = const []}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final server = MockClient((req) async => http.Response(jsonEncode(req.url.path.endsWith('/subscriptions') ? {'firstEditableDay': '2026-11-25', 'days': [], 'subscriptions': subs} : autopay), 200));
  await t.pumpWidget(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      vaultProvider.overrideWithValue(TokenVault.memory({TokenVault.customer: 'c' * 64})),
      apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
    ],
    child: MaterialApp(theme: buildTheme(), home: const AutopayScreen()),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 100));
}

/// A subscription on autopay as the server sends it.
Map<String, dynamic> _sub({Map<String, dynamic>? pack, Map<String, dynamic>? money, Map<String, dynamic>? renewal, String payBy = 'autopay'}) => {
      'id': 1, 'sku': 'M', 'name': 'Gaia Milk', 'qty': 1, 'frequency': 'daily', 'startDate': '2026-11-25', 'status': 'active', 'payBy': payBy,
      'pack': pack, 'money': money, 'renewal': renewal,
    };

void main() {
  test('reads the server\'s autopay answer', () {
    final a = Autopay.fromJson({
      'state': 'active', 'required': true, 'available': true, 'maxAmount': 2000, 'upiHandle': 'me@upi', 'validTill': '2029-11-04',
      'charges': [{'orderNo': 'G1', 'amount': 60, 'status': 'paid', 'day': '2026-11-04', 'failure': null, 'paidAt': '2026-11-05T17:00:00Z'}],
      'unpaid': 0,
    });
    expect(a.active, true);
    expect(a.required, true);
    expect(a.charges.single.status, 'paid');
    expect(a.charges.single.paidAt, isNotNull);
  });

  testWidgets('not paid yet: one Pay button, no limits to choose', (t) async {
    await _show(t, {'state': 'none', 'required': true, 'available': true, 'charges': [], 'unpaid': 0}, subs: [_sub()]);
    expect(find.text('Autopay is off'), findsOneWidget);
    expect(find.text('Pay with UPI'), findsOneWidget);
    for (final l in ['₹2,000', '₹5,000', '₹15,000']) {
      expect(find.text(l), findsNothing);
    }
  });

  testWidgets('waiting for the UPI app', (t) async {
    await _show(t, {'state': 'pending', 'required': true, 'available': true, 'charges': [], 'unpaid': 0}, subs: [_sub()]);
    expect(find.text('Waiting for your UPI app'), findsOneWidget);
    expect(find.text('Pay with UPI'), findsOneWidget);
    await t.pumpWidget(const SizedBox()); // stop its polling timer
  });

  testWidgets('on: UPI ID and the payments', (t) async {
    await _show(t, {
      'state': 'active', 'required': true, 'available': true, 'maxAmount': 2000, 'upiHandle': 'me@upi', 'validTill': '2029-11-04',
      'charges': [
        {'orderNo': 'G1', 'amount': 60, 'status': 'paid', 'day': '2026-11-04'},
        {'orderNo': 'G2', 'amount': 60, 'status': 'notified', 'day': '2026-11-05'},
      ],
      'unpaid': 0,
    });
    expect(find.text('Autopay is on'), findsOneWidget);
    expect(find.textContaining('me@upi'), findsOneWidget);
    expect(find.text('Pay with UPI'), findsNothing);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('On its way'), findsOneWidget);
  });

  test('packs: the calendar and autopay answers carry them; old answers still read', () {
    final cal = SubCalendar.fromJson({
      'firstEditableDay': '2026-11-25', 'cutoffHour': 21, 'days': [],
      'subscriptions': [
        {'id': 1, 'sku': 'M', 'name': 'Milk', 'qty': 1, 'frequency': 'daily', 'startDate': '2026-11-25', 'status': 'active', 'renews': false},
        {'id': 2, 'sku': 'C', 'name': 'Curd', 'qty': 1, 'frequency': 'daily', 'startDate': '2026-11-25', 'status': 'active'},
      ],
      'pack': {'daysLeft': 12, 'paidTill': '2026-12-07', 'open': {'status': 'notified', 'amount': 1500, 'days': 30}, 'unpaid': false},
    });
    expect(cal.pack!.daysLeft, 12);
    expect(cal.pack!.paidTill, DateTime(2026, 12, 7));
    expect(cal.pack!.open!.amount, 1500);
    expect(cal.subscriptions[0].renews, false);
    expect(cal.subscriptions[1].renews, true);
    expect(SubCalendar.fromJson({'firstEditableDay': '2026-11-25', 'days': [], 'subscriptions': []}).pack, isNull);
    final c = AutopayCharge.fromJson({'kind': 'pack', 'days': 30, 'orderNo': '30 deliveries', 'amount': 1500, 'status': 'paid'});
    expect(c.pack, true);
    expect(AutopayCharge.fromJson({'orderNo': 'G1', 'amount': 60, 'status': 'paid'}).pack, false);
  });

  testWidgets('the renewal: when, how much, for how many deliveries', (t) async {
    await _show(t, {
      'state': 'active', 'required': true, 'available': true, 'upiHandle': 'me@upi',
      'charges': [{'kind': 'pack', 'days': 30, 'orderNo': '30 deliveries', 'amount': 1500, 'status': 'paid', 'paidAt': '2026-10-29T17:00:00Z'}],
    }, subs: [
      _sub(pack: {'daysLeft': 3, 'paidTill': '2026-11-28', 'open': null, 'unpaid': false}, money: {'paid': 1500, 'used': 1350, 'usedDays': 27, 'left': 150, 'coming': []},
          renewal: {'amount': 1450, 'days': 29, 'on': '2026-11-21'}),
      _sub(payBy: 'wallet', money: {'paid': 100, 'used': 0, 'left': 100, 'coming': []}),
    ]);
    expect(find.text('Around Sat, 21 Nov, for 29 deliveries'), findsOneWidget); // (the wallet one is not here)
    expect(find.text('₹1,450'), findsOneWidget);
    expect(find.text('Each payment covers 1 month'), findsOneWidget); // the default when the server sends none
    expect(find.text('Try again'), findsNothing);
    await t.scrollUntilVisible(find.text('30 deliveries'), 300);
    expect(find.text('Paid'), findsOneWidget);
  });

  test('period: labels, ends and the server\'s answer', () {
    expect(PackPeriod.fourWeeks.label, '4 weeks');
    expect(const PackPeriod('days', 45).label, '45 days');
    expect(PackPeriod.fourWeeks.end(DateTime(2027, 1, 1)), DateTime(2027, 1, 29));
    expect(PackPeriod.oneMonth.end(DateTime(2027, 1, 15)), DateTime(2027, 2, 15));
    expect(PackPeriod.oneMonth.end(DateTime(2027, 1, 31)), DateTime(2027, 3, 1));
    expect(Autopay.fromJson({'state': 'active', 'period': {'unit': 'weeks', 'len': 4}, 'charges': []}).period, PackPeriod.fourWeeks);
    expect(Autopay.fromJson({'state': 'active', 'charges': []}).period, PackPeriod.oneMonth);
  });

  testWidgets('not collected: Try again', (t) async {
    await _show(t, {'state': 'active', 'required': true, 'available': true, 'period': {'unit': 'days', 'len': 45}, 'charges': []},
        subs: [_sub(pack: {'daysLeft': 0, 'balance': 0, 'open': null, 'unpaid': true}, money: {'paid': 1500, 'used': 1500, 'usedDays': 30, 'left': 0, 'coming': []}, renewal: {'amount': 1500, 'days': 30, 'on': '2026-11-21'})]);
    expect(find.text('Each payment covers 45 days'), findsOneWidget);
    expect(find.text('The last payment could not be collected'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  test('saving a subscription without autopay gives the UPI page and the first amount', () async {
    final api = Api(client: MockClient((req) async {
      final b = jsonDecode(req.body) as Map<String, dynamic>;
      expect(b['period'], {'unit': 'weeks', 'len': 4});
      return http.Response(jsonEncode({'id': 7, 'url': 'https://pay.easebuzz.in/pay/AK1', 'pack': {'status': 'pending', 'amount': 700, 'days': 28}}), 201);
    }), base: 'http://test');
    final r = await api.createSubscription('t', sku: 'M1', qty: 1, plan: SubPlan(frequency: Frequency.daily, start: DateTime(2026, 11, 25)),
        to: const Customer(name: 'A', phone: '9000000001', address: 'Test street'), period: PackPeriod.fourWeeks);
    expect(r.id, 7);
    expect(r.payUrl, 'https://pay.easebuzz.in/pay/AK1');
    expect(r.amount, 700);
    final on = Api(client: MockClient((_) async => http.Response(jsonEncode({'id': 8, 'pack': {'status': 'pending', 'amount': 700, 'days': 28}}), 201)), base: 'http://test');
    expect((await on.createSubscription('t', sku: 'M1', qty: 1, plan: SubPlan(frequency: Frequency.daily, start: DateTime(2026, 11, 25)),
        to: const Customer(name: 'A', phone: '9000000001', address: 'Test street'))).payUrl, isNull);
  });

  test('a 402 from the server carries its code', () async {
    final api = Api(client: MockClient((_) async => http.Response(jsonEncode({'error': 'Set up UPI Autopay to start a subscription.', 'code': 'autopay_required'}), 402)), base: 'http://test');
    try {
      await api.autopay('t');
      fail('should throw');
    } on ApiException catch (e) {
      expect(e.code, 'autopay_required');
    }
  });
}
