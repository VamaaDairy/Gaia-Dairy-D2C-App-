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

Future<void> _show(WidgetTester t, Map<String, dynamic> autopay, {Widget home = const AutopayScreen()}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final server = MockClient((req) async => http.Response(jsonEncode(autopay), 200));
  await t.pumpWidget(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      vaultProvider.overrideWithValue(TokenVault.memory({TokenVault.customer: 'c' * 64})),
      apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
    ],
    child: MaterialApp(theme: buildTheme(), home: home),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 100));
}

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

  testWidgets('off: limits and the set-up button', (t) async {
    await _show(t, {'state': 'none', 'required': true, 'available': true, 'charges': [], 'unpaid': 0});
    expect(find.text('Autopay is off'), findsOneWidget);
    expect(find.text('Set up autopay'), findsOneWidget);
    for (final l in ['₹2,000', '₹3,000', '₹5,000', '₹10,000', '₹15,000']) {
      expect(find.text(l), findsOneWidget);
    }
    expect(find.text('How it works'), findsOneWidget);
  });

  testWidgets('waiting for the UPI app', (t) async {
    await _show(t, {'state': 'pending', 'required': true, 'available': true, 'charges': [], 'unpaid': 0});
    expect(find.text('Waiting for your UPI app'), findsOneWidget);
    expect(find.text('Open the autopay page again'), findsOneWidget);
    await t.pumpWidget(const SizedBox()); // stop its polling timer
  });

  testWidgets('on: limit, UPI ID and the payments', (t) async {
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
    expect(find.text('Set up autopay'), findsNothing);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('Debit due'), findsOneWidget);
  });

  test('eNACH: bank approving is enough to start a subscription, UPI waiting is not', () {
    final bank = Autopay.fromJson({'state': 'pending', 'kind': 'enach', 'required': true, 'available': true, 'charges': [], 'unpaid': 0});
    expect(bank.approving, true);
    expect(bank.readyForSubscription, true);
    final upi = Autopay.fromJson({'state': 'pending', 'kind': 'upi', 'required': true, 'available': true, 'charges': [], 'unpaid': 0});
    expect(upi.approving, false);
    expect(upi.readyForSubscription, false);
    final none = Autopay.fromJson({'state': 'pending', 'required': true, 'available': true, 'charges': [], 'unpaid': 0});
    expect(none.readyForSubscription, false);
  });

  testWidgets('eNACH waiting for the bank: no set-up button, no polling', (t) async {
    await _show(t, {'state': 'pending', 'kind': 'enach', 'required': true, 'available': true, 'charges': [], 'unpaid': 0});
    expect(find.text('Your bank is approving it'), findsOneWidget);
    expect(find.text('Set up autopay'), findsNothing);
    expect(find.text('Open the autopay page again'), findsNothing);
  });

  testWidgets('eNACH on: the bank account and a pending debit', (t) async {
    await _show(t, {
      'state': 'active', 'kind': 'enach', 'required': true, 'available': true, 'maxAmount': 2000, 'bankAccount': 'XXXXXXXX2828', 'validTill': '2029-11-04',
      'charges': [{'orderNo': 'G5', 'amount': 60, 'status': 'pending', 'day': '2026-11-05'}],
      'unpaid': 0,
    });
    expect(find.textContaining('bank account XXXXXXXX2828'), findsOneWidget);
    expect(find.text('Debit due'), findsOneWidget);
    await t.scrollUntilVisible(find.textContaining('straight from your bank account'), 300);
    expect(find.textContaining('straight from your bank account'), findsOneWidget);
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

  testWidgets('pack: deliveries left, next payment and the paid pack', (t) async {
    await _show(t, {
      'state': 'active', 'kind': 'upi', 'required': true, 'available': true, 'maxAmount': 5000, 'upiHandle': 'me@upi',
      'pack': {'daysLeft': 3, 'paidTill': '2026-11-28', 'balance': 150, 'open': {'status': 'notified', 'amount': 1500, 'days': 30}, 'unpaid': false},
      'charges': [{'kind': 'pack', 'days': 30, 'orderNo': '30 deliveries', 'amount': 1500, 'status': 'paid', 'paidAt': '2026-10-29T17:00:00Z'}],
      'unpaid': 0,
    });
    expect(find.text('3 paid deliveries left'), findsOneWidget);
    expect(find.textContaining('Next payment: ₹1,500 for 30 deliveries'), findsOneWidget);
    expect(find.text('Each payment covers 1 month'), findsOneWidget); // the default when the server sends none
    expect(find.text('Change'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    await t.scrollUntilVisible(find.text('30 deliveries'), 300);
    expect(find.text('30 deliveries'), findsOneWidget);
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

  testWidgets('pack card: the chosen period', (t) async {
    await _show(t, {
      'state': 'active', 'kind': 'upi', 'required': true, 'available': true, 'maxAmount': 5000, 'period': {'unit': 'days', 'len': 45},
      'pack': {'daysLeft': 10, 'open': null, 'unpaid': false}, 'charges': [], 'unpaid': 0,
    });
    expect(find.text('Each payment covers 45 days'), findsOneWidget);
  });

  testWidgets('from Subscribe: only limits that cover the first payment', (t) async {
    await _show(t, {'state': 'none', 'required': true, 'available': true, 'charges': [], 'unpaid': 0}, home: const AutopayScreen(forSubscription: true, payment: 4500));
    expect(find.text('₹2,000'), findsNothing);
    expect(find.text('₹3,000'), findsNothing);
    expect(find.text('₹10,000'), findsOneWidget); // 4,500 + room for the fee and price changes
    expect(find.text('₹15,000'), findsOneWidget);
    expect(find.textContaining('Last step: set up autopay'), findsOneWidget);
  });

  testWidgets('pack not collected: Try again', (t) async {
    await _show(t, {
      'state': 'active', 'kind': 'upi', 'required': true, 'available': true, 'maxAmount': 5000,
      'pack': {'daysLeft': 0, 'paidTill': null, 'balance': 0, 'open': null, 'unpaid': true},
      'charges': [{'kind': 'pack', 'days': 30, 'orderNo': '30 deliveries', 'amount': 1500, 'status': 'unpaid'}],
      'unpaid': 0,
    });
    expect(find.text('0 paid deliveries left'), findsOneWidget);
    expect(find.textContaining('could not collect your last payment'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.textContaining('could not be collected by autopay'), findsNothing); // a pack is not a debt
  });

  testWidgets('unpaid after the retries is shown', (t) async {
    await _show(t, {'state': 'active', 'required': true, 'available': true, 'maxAmount': 2000, 'charges': [{'orderNo': 'G3', 'amount': 90, 'status': 'unpaid'}], 'unpaid': 90});
    expect(find.textContaining('₹90 could not be collected'), findsOneWidget);
    expect(find.text('Not collected'), findsOneWidget);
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
