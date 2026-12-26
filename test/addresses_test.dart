import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/screens/addresses_screen.dart';
import 'package:gaia_shop/screens/checkout_screen.dart';
import 'package:gaia_shop/screens/edit_profile_screen.dart';
import 'package:gaia_shop/screens/my_calendar_screen.dart';
import 'package:gaia_shop/screens/subscribe_screen.dart';
import 'package:gaia_shop/store/cart.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _milk = Product(sku: 'M1', name: 'Gaia Milk', category: 'Milk', subCategory: '', mrp: 25, price: 25, size: '500 ml');

Map<String, dynamic> _addr(int id, String label, String house, {bool main = false}) => {
      'id': id, 'label': label, 'houseNo': house, 'street': 'Shankar Nagar', 'landmark': null, 'address': '$house, Shankar Nagar, Raipur, Chhattisgarh',
      'pincode': '492001', 'lat': 21.25, 'lng': 81.63, 'isDefault': main,
    };
final _home = _addr(1, 'Home', '12', main: true), _work = _addr(2, 'Work', '7B');

/// What the app sent: "POST /orders" -> body.
final _sent = <String, Map<String, dynamic>>{};

Future<ProviderContainer> _show(WidgetTester t, Widget screen, {Map<String, Object? Function()> on = const {}, List<Map<String, dynamic>>? book}) async {
  _sent.clear();
  SharedPreferences.setMockInitialValues({
    'gaia_customer_v1': jsonEncode({'name': 'Asha Verma', 'phone': '9876543210', 'address': '12, Shankar Nagar, Raipur, Chhattisgarh', 'pincode': '492001', 'lat': 21.25, 'lng': 81.63}),
  });
  final prefs = await SharedPreferences.getInstance();
  final server = MockClient((req) async {
    final key = '${req.method} ${req.url.path.replaceFirst('/api/shop', '')}';
    if (req.body.isNotEmpty) _sent[key] = jsonDecode(req.body) as Map<String, dynamic>;
    final own = on[key];
    if (own != null) return http.Response(jsonEncode(own()), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    return http.Response(
        jsonEncode(switch (key) {
          'GET /customer/addresses' => {'addresses': book ?? [_home, _work]},
          'POST /area' => {'ok': true},
          'GET /wallet' => {'balance': 500, 'entries': []},
          'GET /autopay' => {'state': 'active', 'required': true, 'available': true, 'kind': 'upi', 'charges': [], 'unpaid': 0},
          _ => <String, dynamic>{},
        }),
        200);
  });
  t.view.physicalSize = const Size(1800, 6000); // wide: the test font draws every letter as a square
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    vaultProvider.overrideWithValue(TokenVault.memory({TokenVault.customer: 'c' * 64})),
    apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
  ]);
  addTearDown(c.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: MaterialApp(theme: buildTheme(), home: screen)));
  await _settle(t);
  return c;
}

/// A few frames: some screens have a spinner that never settles.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Map<String, dynamic> _calendar({List<String> vacation = const [], Map<String, dynamic>? pack, bool subs = true}) => {
      'firstEditableDay': ymd(DateTime.now().add(const Duration(days: 2))),
      'cutoffHour': 21,
      'days': [],
      'subscriptions': [
        if (subs) {'id': 5, 'sku': 'M1', 'name': 'Gaia Milk', 'qty': 1, 'price': 25, 'frequency': 'daily', 'weekdays': [], 'everyN': null, 'startDate': '2026-12-01', 'endDate': null, 'status': 'active', 'renew': true},
      ],
      'pack': pack,
      'vacationDays': vacation,
      'deliverTo': {'address': _home['address'], 'pincode': '492001', 'notes': 'Ring the bell'},
    };

void main() {
  testWidgets('checkout shows the saved address and can send one order to another one', (t) async {
    final c = await _show(t, const SizedBox());
    c.read(cartProvider.notifier).add(_milk);
    await t.pumpWidget(UncontrolledProviderScope(container: c, child: MaterialApp(theme: buildTheme(), home: const CheckoutScreen())));
    await _settle(t);
    expect(find.text('12, Shankar Nagar, Raipur, Chhattisgarh'), findsOneWidget);
    await t.tap(find.text('Deliver to a different address'));
    await _settle(t);
    await t.tap(find.text('Work'));
    await _settle(t);
    expect(find.text('7B, Shankar Nagar, Raipur, Chhattisgarh'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Delivery instructions (optional)'), 'Leave at the gate');
    await t.tap(find.text('Place order'));
    await _settle(t);
    expect(_sent['POST /orders']!['addressId'], 2);
    expect(_sent['POST /orders']!['address'], startsWith('7B'));
    expect(_sent['POST /orders']!['notes'], 'Leave at the gate');
  });

  testWidgets('a new address needs house, street and a Raipur pincode; the pin is found by itself', (t) async {
    await _show(t, const AddressFormScreen(), book: [], on: {
      'GET /geo/autocomplete': () => {
            'suggestions': [
              {'title': 'Civil Lines', 'address': 'Civil Lines, Raipur', 'lat': 21.24, 'lng': 81.65}
            ]
          },
      'POST /customer/addresses': () => {'address': _addr(9, 'Home', '4'), 'addresses': [_addr(9, 'Home', '4')]},
    });
    Future<void> save(String problem) async {
      await t.tap(find.text('Save address'));
      await t.pump();
      expect(find.textContaining(problem), findsOneWidget);
    }

    await save('enter your street, society');
    await t.enterText(find.widgetWithText(TextField, 'Street, society or colony'), 'Civil Lines');
    await t.enterText(find.widgetWithText(TextField, 'Pincode'), '400001');
    await save('Raipur pincode');
    // found on the map or not, the house number is always needed
    await t.enterText(find.widgetWithText(TextField, 'Pincode'), '492001');
    await _settle(t);
    await save('flat or house number');
    await t.enterText(find.widgetWithText(TextField, 'Flat / house no.'), '4');
    expect(_sent.containsKey('POST /customer/addresses'), isFalse);
    // no map: the typed address is looked up, and saved with the match's pin once the customer says it is right
    await save('Check the pin on the map');
    expect(_sent.containsKey('POST /customer/addresses'), isFalse);
    await t.ensureVisible(find.text('Yes, this is right'));
    await t.tap(find.text('Yes, this is right'));
    await t.pump();
    await t.tap(find.text('Save address'));
    await _settle(t);
    expect(_sent['POST /customer/addresses']?['lat'], 21.24);
    expect(_sent['POST /customer/addresses']?['lng'], 81.65);
  });

  testWidgets('a saved address is changed in place; the main one cannot be removed', (t) async {
    await _show(t, const AddressesScreen(), on: {
      'PUT /customer/addresses/2': () => {'address': _addr(2, 'Work', '9C'), 'addresses': [_home, _addr(2, 'Work', '9C')]},
    });
    expect(find.text('Remove'), findsOneWidget);
    await t.tap(find.text('Change').last);
    await _settle(t);
    await t.enterText(find.widgetWithText(TextField, 'Flat / house no.'), '9C');
    await t.tap(find.text('Save address'));
    await _settle(t);
    expect(_sent['PUT /customer/addresses/2'], containsPair('houseNo', '9C'));
    expect(_sent['PUT /customer/addresses/2'], containsPair('lat', 21.25));
    expect(find.textContaining('9C, Shankar Nagar'), findsOneWidget);
  });

  testWidgets('subscribing asks where it goes before paying, and sends the instructions', (t) async {
    await _show(t, SubscribeScreen(product: _milk), on: {
      'GET /subscriptions': () => _calendar(subs: false)..['deliverTo'] = null,
      'POST /subscriptions': () => {'id': 9},
    });
    await t.tap(find.text('CONFIRM SUBSCRIPTION'));
    await _settle(t);
    expect(find.textContaining('12, Shankar Nagar'), findsOneWidget);
    expect(_sent.containsKey('POST /subscriptions'), isFalse);
    await t.tap(find.text('Deliver to a different address'));
    await _settle(t);
    await t.tap(find.text('Work'));
    await _settle(t);
    await t.enterText(find.widgetWithText(TextField, 'Delivery instructions (optional)'), 'Call first');
    await t.tap(find.text('Confirm subscription'));
    await _settle(t);
    expect(_sent['POST /subscriptions'], containsPair('addressId', 2));
    expect(_sent['POST /subscriptions'], containsPair('notes', 'Call first'));
  });

  testWidgets('calendar: amount and deliveries left, address, and a vacation that can be ended', (t) async {
    final from = DateTime.now().add(const Duration(days: 5)), to = DateTime(from.year, from.month, from.day + 1);
    await _show(t, const MyCalendarScreen(), on: {
      'GET /subscriptions': () => _calendar(vacation: [ymd(from), ymd(to)], pack: {'daysLeft': 12, 'balance': 300, 'paidTill': '2027-01-05', 'unpaid': false, 'period': {'unit': 'month', 'len': 1}}),
      'PUT /subscriptions/vacation': () => {'ok': true, 'days': 2},
    });
    expect(find.text('₹300'), findsOneWidget);
    expect(find.text('Amount left'), findsOneWidget);
    expect(find.text('12'), findsWidgets);
    expect(find.text('Deliveries left'), findsOneWidget);
    expect(find.text('05 Jan 2027'), findsOneWidget);
    expect(find.textContaining('Instructions: Ring the bell'), findsOneWidget);
    await t.tap(find.text('End'));
    await _settle(t);
    expect(_sent['PUT /subscriptions/vacation'], {'from': ymd(from), 'to': ymd(to), 'skip': false});
  });

  testWidgets('calendar: paid from the wallet, it shows the locked amount and how far it goes', (t) async {
    await _show(t, const MyCalendarScreen(), on: {
      'GET /subscriptions': () => _calendar(),
      'GET /wallet': () => {
            'balance': 250, 'entries': [],
            // the server reports the locked (reserved) amount and days left at the top level
            'subscription': {'payBy': 'wallet', 'active': true, 'reserved': 250, 'daysLeft': 10, 'paidTill': '2026-12-30', 'wallet': {'balance': 250, 'canRenew': true, 'needed': 0, 'deliveriesLeft': 10}},
          },
    });
    expect(find.text('₹250'), findsOneWidget);
    expect(find.text('Locked for deliveries'), findsOneWidget);
    expect(find.textContaining("can't be spent on anything else"), findsOneWidget);
    expect(find.text('Pay to start your deliveries'), findsNothing);
  });

  testWidgets('profile: an old full name is split, and the dates are sent', (t) async {
    await _show(t, const EditProfileScreen(), on: {
      'PATCH /customer/me': () => {'customer': {'name': 'Asha Verma', 'phone': '9876543210', 'firstName': 'Asha', 'lastName': 'Verma'}},
    });
    expect(find.widgetWithText(TextField, 'First name'), findsOneWidget);
    await t.tap(find.text('Save changes'));
    await _settle(t);
    expect(_sent['PATCH /customer/me'], {'firstName': 'Asha', 'lastName': 'Verma', 'dob': null, 'anniversary': null});
  });
}
