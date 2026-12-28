import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/models.dart' show DayKind, ymd;
import 'package:gaia_shop/screens/autopay_screen.dart';
import 'package:gaia_shop/screens/my_calendar_screen.dart';
import 'package:gaia_shop/screens/subscription_passbook.dart';
import 'package:gaia_shop/screens/wallet_screen.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/store/subscriptions.dart';
import 'package:gaia_shop/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Set to a folder to also save what the screens look like: --dart-define=SHOTS=/some/folder
const _shots = String.fromEnvironment('SHOTS');

final _now = DateTime.now();
DateTime _d(int n) => DateTime(_now.year, _now.month, _now.day + n);
String _in(int n) => ymd(_d(n));
final _sent = <String>[];
Map<String, dynamic> _patchReply = {'ok': true};

/// [n] deliveries of [each], from tomorrow, as the server sends them
Map<String, dynamic> _sub(int id, {String name = 'Gaia Toned Milk', int qty = 2, num price = 31, int n = 4, int used = 3, String payBy = 'wallet', Map<String, dynamic>? renewal, bool renews = true, bool paid = true, bool unpaid = false}) {
  final each = price * qty;
  return {
    'id': id, 'sku': 'M$id', 'name': name, 'size': '500 ml', 'price': price, 'qty': qty, 'frequency': 'daily', 'startDate': _in(-used), 'status': 'active', 'payBy': payBy, 'renews': renews,
    'address': '1, AIIMS Road, Raipur', 'each': each,
    'pack': paid ? {'daysLeft': n, 'balance': each * n, 'paidTill': n > 0 ? _in(n) : null, 'open': null, 'unpaid': unpaid} : null,
    'paidDays': [if (paid) for (var i = 1; i <= n; i++) _in(i)],
    'money': paid
        ? {'paid': each * (used + n), 'used': each * used, 'usedDays': used, 'left': each * n, 'coming': [for (var i = 1; i <= n; i++) {'day': _in(i), 'qty': qty, 'amount': each, 'left': each * (n - i), 'ordered': false}]}
        : null,
    'renewal': renewal,
  };
}

Future<void> _show(WidgetTester t, List<Map<String, dynamic>> subs, {String autopay = 'none', Widget home = const MyCalendarScreen(), bool tall = true}) async {
  _sent.clear();
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final calendar = {
    'today': _in(0), 'firstEditableDay': _in(1), 'cutoffHour': 21, 'subscriptions': subs, 'deliverTo': {'address': '1, AIIMS Road, Raipur', 'notes': null},
    'days': [
      for (var i = 0; i < 40; i++)
        {'day': _in(i), 'state': i == 0 ? 'none' : 'planned', 'editable': i > 0, 'items': [if (i > 0) for (final s in subs) {'subscriptionId': s['id'], 'sku': s['sku'], 'name': s['name'], 'qty': s['qty'], 'planQty': s['qty'], 'changed': false}]},
    ],
  };
  final server = MockClient((req) async {
    _sent.add('${req.method} ${req.url.path} ${req.body}');
    if (req.url.path.endsWith('/wallet')) {
      return http.Response(jsonEncode({'balance': 662, 'topup': {'min': 100, 'max': 10000}, 'subscription': {'payBy': 'wallet', 'active': true}, 'entries': [
        {'amount': -434, 'balanceAfter': 662, 'kind': 'sub_fund', 'label': 'Set aside for subscription', 'at': '2026-12-26T06:30:00Z'},
        {'amount': 1000, 'balanceAfter': 1096, 'kind': 'topup', 'label': 'Money added', 'at': '2026-12-26T06:20:00Z'},
      ]}), 200);
    }
    if (req.url.path.endsWith('/autopay')) {
      return http.Response(jsonEncode({'state': autopay, 'required': true, 'available': true, 'upiHandle': 'asha@upi', 'validTill': '2029-12-20', 'charges': [
        if (autopay == 'active') {'kind': 'pack', 'days': 30, 'orderNo': '30 deliveries', 'amount': 1860, 'status': 'paid', 'paidAt': '2026-12-20T06:00:00Z'},
      ]}), 200);
    }
    if (req.url.path.endsWith('/subscriptions')) return http.Response(jsonEncode(calendar), 200);
    if (req.method == 'PATCH') return http.Response(jsonEncode(_patchReply), 200);
    return http.Response('{}', 200);
  });
  t.view.physicalSize = tall ? const Size(1800, 6000) : const Size(1170, 3400);
  t.view.devicePixelRatio = tall ? 2.5 : 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      vaultProvider.overrideWithValue(TokenVault.memory({TokenVault.customer: 'c' * 64})),
      apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
    ],
    child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(), home: home),
  ));
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('from the wallet: the sums, each delivery with what is left, and where it ends', (t) async {
    await _show(t, [_sub(1)]);
    expect(find.text('Tomorrow'), findsNWidgets(2)); // the next delivery, and the first line of the list
    expect(find.text('Deliveries left'), findsOneWidget);
    expect(find.text('One delivery: 2 × ₹31'), findsOneWidget);
    expect(find.text('3 deliveries received'), findsOneWidget);
    expect(find.text('− ₹186'), findsOneWidget);
    for (final left in ['₹186 left', '₹124 left', '₹62 left', '₹0 left']) {
      expect(find.text(left), findsOneWidget);
    }
    expect(find.text('Ends after ${dayName(_d(4))}'), findsOneWidget);
    expect(find.textContaining('utopay'), findsNothing);
    expect(find.textContaining('enews'), findsNothing);
  });

  testWidgets('autopay: when it renews and for how much; the wallet is not mentioned', (t) async {
    await _show(t, [_sub(1, payBy: 'autopay', n: 12, renewal: {'amount': 1860, 'days': 30, 'on': _in(6)})], autopay: 'active');
    expect(find.text('Renews by itself around ${dayName(_d(6))}'), findsOneWidget);
    expect(find.text('₹1,860 for the next 30 deliveries, by UPI Autopay.'), findsOneWidget);
    expect(find.textContaining('allet'), findsNothing);
    expect(find.text('Show all 12 deliveries'), findsOneWidget);
    await t.tap(find.text('Show all 12 deliveries'));
    await t.pump();
    expect(find.text('₹0 left'), findsOneWidget);
  });

  testWidgets('nothing paid yet: Pay is for that subscription', (t) async {
    await _show(t, [_sub(1), _sub(7, payBy: 'autopay', paid: false, renewal: {'amount': 1860, 'days': 30, 'on': null})]);
    expect(find.text('Pay to start your deliveries'), findsOneWidget);
    await t.tap(find.text('Pay with UPI'));
    await t.pump(const Duration(milliseconds: 100));
    expect(_sent.last, 'POST /api/shop/autopay {"subscriptionId":7}');
  });

  testWidgets('a failed payment: Try again', (t) async {
    await _show(t, [_sub(1, payBy: 'autopay', n: 2, unpaid: true, renewal: {'amount': 1860, 'days': 30, 'on': _in(0)})], autopay: 'active');
    expect(find.text('Payment failed'), findsOneWidget);
    await t.tap(find.text('Try again'));
    await t.pump(const Duration(milliseconds: 100));
    expect(_sent.any((s) => s.startsWith('POST /api/shop/autopay/retry')), true);
  });

  testWidgets('several: closed until opened, each with its own money', (t) async {
    await _show(t, [_sub(1), _sub(2, name: 'Gaia Curd', qty: 1, price: 40, n: 6)]);
    expect(find.text('Upcoming deliveries'), findsNothing);
    await t.tap(find.text('See money and upcoming deliveries').last);
    await t.pump();
    expect(find.text('One delivery: 1 × ₹40'), findsOneWidget);
    expect(find.text('₹200 left'), findsOneWidget);
  });

  testWidgets('the calendar shows nothing after the wallet money is used', (t) async {
    await _show(t, [_sub(1)]);
    await t.tap(find.text('Calendar'));
    await t.pump();
    expect(find.text('Going away? Set a vacation'), findsOneWidget);
    final c = ProviderScope.containerOf(t.element(find.byType(MyCalendarScreen)));
    final subs = c.read(subscriptionsProvider);
    expect(subs.on(_d(4))!.count, 2); // the last paid day
    expect(subs.on(_d(5))!.kind, DayKind.none);
    expect(find.text('Upcoming deliveries'), findsNothing);
  });

  testWidgets('wallet: what can be spent, what is set aside, no way of paying to choose', (t) async {
    await _show(t, [_sub(1), _sub(2, payBy: 'autopay')], home: const WalletScreen());
    expect(find.text('Set aside for subscriptions'), findsOneWidget);
    expect(find.text('₹248'), findsOneWidget);
    expect(find.textContaining('utopay'), findsNothing);
  });

  testWidgets('stopping: says where the money goes, then how much came back', (t) async {
    _patchReply = {'ok': true, 'refunded': 744, 'autopayStopped': true};
    addTearDown(() => _patchReply = {'ok': true});
    await _show(t, [_sub(1, payBy: 'autopay', n: 12, renewal: {'amount': 1860, 'days': 30, 'on': _in(6)})], autopay: 'active');
    await t.tap(find.text('Stop'));
    await t.pumpAndSettle();
    expect(find.textContaining('The money left goes to your Gaia wallet.'), findsOneWidget);
    expect(find.textContaining('UPI Autopay is cancelled too'), findsOneWidget);
    expect(find.textContaining('no refund'), findsNothing);
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Stop')));
    await t.pumpAndSettle();
    expect(_sent.where((s) => s.startsWith('PATCH')), ['PATCH /api/shop/subscriptions/1 {"status":"cancelled"}']);
    expect(find.text('Stopped. ₹744 is in your Gaia wallet. Autopay is cancelled.'), findsOneWidget);
    expect(_sent.any((s) => s.startsWith('GET /api/shop/wallet')), true);
  });

  testWidgets('stopping one of two on autopay: autopay is not said to be cancelled', (t) async {
    _patchReply = {'ok': true, 'refunded': 248, 'autopayStopped': false};
    addTearDown(() => _patchReply = {'ok': true});
    await _show(t, [_sub(1, payBy: 'autopay'), _sub(2, payBy: 'autopay', name: 'Gaia Curd')], autopay: 'active');
    await t.tap(find.text('See money and upcoming deliveries').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Stop').first);
    await t.pumpAndSettle();
    expect(find.textContaining('utopay is cancelled'), findsNothing);
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Stop')));
    await t.pumpAndSettle();
    expect(find.text('Stopped. ₹248 is in your Gaia wallet.'), findsOneWidget);
  });

  testWidgets('a narrow phone with large text: nothing overflows', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await _show(t, [_sub(1, payBy: 'autopay', n: 12, renewal: {'amount': 1860, 'days': 30, 'on': _in(6)}), _sub(2)], autopay: 'active', tall: false);
    expect(t.takeException(), isNull);
  }, skip: _shots.isEmpty); // (needs the real fonts: the test font draws every letter as a square)

  testWidgets('pictures', (t) async {
    if (_shots.isEmpty) return;
    Future<void> shot(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('$_shots/$name.png'));
    await _show(t, [_sub(1)], tall: false);
    await shot('sub-wallet');
    await t.tap(find.text('Calendar'));
    await t.pump(const Duration(milliseconds: 300));
    await shot('sub-calendar');
    await t.pumpWidget(const SizedBox());
    final auto = _sub(1, payBy: 'autopay', n: 12, used: 18, renewal: {'amount': 1860, 'days': 30, 'on': _in(6)});
    await _show(t, [auto], autopay: 'active', tall: false);
    await shot('sub-autopay');
    await t.pumpWidget(const SizedBox());
    await _show(t, [auto, _sub(2, name: 'Gaia Curd', qty: 1, price: 40, n: 6), _sub(3, name: 'Gaia Paneer', qty: 1, price: 90, payBy: 'autopay', paid: false, renewal: {'amount': 2700, 'days': 30, 'on': null})], tall: false);
    await shot('sub-three');
    await t.pumpWidget(const SizedBox());
    await _show(t, [auto], autopay: 'active', home: const AutopayScreen(), tall: false);
    await shot('autopay');
    await t.pumpWidget(const SizedBox());
    await _show(t, [_sub(1)], home: const WalletScreen(), tall: false);
    await shot('wallet');
  });

  setUpAll(() async {
    if (_shots.isEmpty) return;
    final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final f in manifest) {
      final l = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List) {
        l.addFont(rootBundle.load(a['asset'] as String));
      }
      await l.load();
    }
  });
}
