import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/form_parts.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/screens/addresses_screen.dart';
import 'package:gaia_shop/screens/customer_login_screen.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Set to a folder to also save what each step looks like: --dart-define=SHOTS=/some/folder
const _shots = String.fromEnvironment('SHOTS');

final _sent = <String, Map<String, dynamic>>{};
final _asked = <String>[];

const _shankar = {'title': 'Shankar Nagar', 'address': 'Shankar Nagar, Raipur, Chhattisgarh, 492004, India', 'lat': 21.25, 'lng': 81.67};

Future<void> _show(WidgetTester t, Widget screen, {List<Map<String, dynamic>> places = const [_shankar]}) async {
  _sent.clear();
  _asked.clear();
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final server = MockClient((req) async {
    final key = '${req.method} ${req.url.path.replaceFirst('/api/shop', '')}';
    if (req.body.isNotEmpty) _sent[key] = jsonDecode(req.body) as Map<String, dynamic>;
    if (key == 'GET /geo/autocomplete') _asked.add(req.url.queryParameters['q']!);
    return http.Response(
        jsonEncode(switch (key) {
          'GET /geo/autocomplete' => {'suggestions': places},
          'GET /geo/reverse' => {'address': 'New Shanti Nagar, Geetanjali Colony, Raipur, Chhattisgarh, 492004, India', 'pincode': '492004'},
          'POST /customer/otp' => {'resendAfter': 30},
          'GET /customer/addresses' => {'addresses': []},
          _ => <String, dynamic>{},
        }),
        200);
  });
  // an iPhone 13
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  t.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(t.view.reset);
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    vaultProvider.overrideWithValue(TokenVault.memory({TokenVault.customer: 'c' * 64})),
    apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
  ]);
  addTearDown(c.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(), home: screen)));
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder _in(String label) => find.widgetWithText(TextField, label);

Future<void> _type(WidgetTester t, String label, String text) async {
  await t.ensureVisible(_in(label));
  await t.enterText(_in(label), text);
  await _settle(t);
}

/// The phone's keyboard takes the bottom of the screen while a field is being typed in.
void _keyboard(WidgetTester t, bool up) {
  t.view.viewInsets = up ? const FakeViewPadding(bottom: 336 * 3) : FakeViewPadding.zero;
  t.view.padding = FakeViewPadding(top: 47 * 3, bottom: up ? 0 : 34 * 3);
}

Future<void> _shot(WidgetTester t, String name) async {
  if (_shots.isEmpty) return;
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await t.pump();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_shots/$name.png'));
}

Future<void> _toAddress(WidgetTester t) async {
  await _type(t, 'First name', 'Asha');
  await _type(t, 'Last name', 'Verma');
  await t.tap(find.text('Continue'));
  await _settle(t);
  await t.tap(find.text('Skip for now'));
  await _settle(t);
}

void main() {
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

  testWidgets('sign-up asks one thing per screen: name, special days, address', (t) async {
    await _show(t, const CustomerLoginScreen(startWithSignUp: true));
    await _shot(t, '1-name');
    expect(_in('First name'), findsOneWidget);
    expect(find.text('Date of birth (optional)'), findsNothing);
    expect(_in('Pincode'), findsNothing);
    await t.tap(find.text('Continue'));
    await t.pump();
    expect(find.text('Please enter your first name.'), findsOneWidget);
    await _type(t, 'First name', 'Asha');
    await _type(t, 'Last name', 'Verma');
    await t.tap(find.text('Continue'));
    await _settle(t);

    expect(find.text('Date of birth (optional)'), findsOneWidget);
    expect(find.text('Marriage anniversary (optional)'), findsOneWidget);
    expect(_in('First name'), findsNothing);
    await _shot(t, '2-days');
    await t.tap(find.text('Skip for now'));
    await _settle(t);

    expect(find.text('Where do we deliver?'), findsOneWidget);
    // the current location first, typing next, the map last
    double y(Finder f) => t.getTopLeft(f).dy;
    expect(y(find.text('Use my current location')), lessThan(y(_in('Street, society or colony'))));
    expect(y(_in('Street, society or colony')), lessThan(y(find.text('Locate on the map instead'))));
    await _shot(t, '3-address');

    // back goes one page at a time and keeps what was typed
    await t.tap(find.byIcon(Icons.arrow_back_rounded));
    await _settle(t);
    await t.tap(find.byIcon(Icons.arrow_back_rounded));
    await _settle(t);
    expect(find.text('Asha'), findsOneWidget);
  });

  testWidgets('the typed address shows where it was found, and the house number is always needed', (t) async {
    await _show(t, const CustomerLoginScreen(startWithSignUp: true));
    await _toAddress(t);
    await _type(t, 'Street, society or colony', 'Shankar');
    expect(find.text('Shankar Nagar'), findsOneWidget);
    await _shot(t, '4-suggestions');
    await t.tap(find.text('Shankar Nagar'));
    await _settle(t);
    expect(find.text('Found on the map'), findsOneWidget);
    expect(find.text('492004'), findsOneWidget); // its pincode is filled in
    await _shot(t, '5-found');
    await t.tap(find.text('Continue'));
    await _settle(t);
    expect(find.text('Enter your flat or house number.'), findsOneWidget);
    await _type(t, 'Flat / house no.', '12');
    await t.tap(find.text('Continue'));
    await _settle(t);
    expect(find.text('Your mobile number'), findsOneWidget);
  });

  testWidgets('the keyboard: six pincode digits close it, a tap outside closes it, and Save stays above it', (t) async {
    await _show(t, const AddressFormScreen());
    await t.showKeyboard(_in('Pincode'));
    _keyboard(t, true);
    await _settle(t);
    expect(t.testTextInput.isVisible, isTrue);
    expect(t.getBottomLeft(find.widgetWithText(FilledButton, 'Save address')).dy, lessThanOrEqualTo(844 - 336));
    await _shot(t, '6-keyboard');
    await t.enterText(_in('Pincode'), '49200');
    await _settle(t);
    expect(t.testTextInput.isVisible, isTrue);
    await t.enterText(_in('Pincode'), '492001');
    await _settle(t);
    expect(t.testTextInput.isVisible, isFalse);

    await t.showKeyboard(_in('Pincode'));
    await _settle(t);
    expect(t.testTextInput.isVisible, isTrue);
    await t.tapAt(t.getCenter(find.text('or type your address')));
    await _settle(t);
    expect(t.testTextInput.isVisible, isFalse);
  });

  testWidgets('a street the map does not know is not pinned somewhere else', (t) async {
    await _show(t, const AddressFormScreen(), places: const [
      {'title': 'Raipur', 'address': 'Raipur, Chhattisgarh, India', 'lat': 21.2, 'lng': 81.6}
    ]);
    await _type(t, 'Street, society or colony', 'Qwertypur Lane');
    await _type(t, 'Pincode', '492001');
    await _type(t, 'Flat / house no.', '4');
    expect(find.textContaining('We could not find this address'), findsOneWidget);
    await t.tap(find.text('Save address'));
    await _settle(t);
    expect(_sent.containsKey('POST /customer/addresses'), isFalse);
  });

  testWidgets('a chosen match keeps its pin when the pincode is corrected, and is dropped for another street', (t) async {
    await _show(t, const AddressFormScreen());
    await _type(t, 'Street, society or colony', 'Shankar');
    await t.tap(find.text('Shankar Nagar'));
    await _settle(t);
    final before = _asked.length;
    await _type(t, 'Pincode', '492007');
    expect(_asked.length, before);
    expect(find.text('Found on the map'), findsOneWidget);
    await t.enterText(_in('Street, society or colony'), 'Civil Lines');
    await t.pump();
    expect(find.text('Found on the map'), findsNothing);
  });

  test('a place matches the typed street by the words that name it', () {
    PlaceSuggestion p(String a) => PlaceSuggestion(title: a, address: '$a, Raipur, Chhattisgarh', lat: 0, lng: 0);
    expect(streetMatch(p('Shankar Nagar'), 'Shankarnagar'), 2);
    expect(streetMatch(p('MiG 51, Shankar Nagar'), 'shankar nagar road'), 2);
    expect(streetMatch(p('Civil Lines'), 'Shankar Nagar'), 0);
    expect(streetMatch(p('Tatibandh'), 'Some Nagar, Raipur'), 0);
    expect(streetMatch(p('Avani Vihar, Mowa'), 'Avanti Vihar'), 0);
    expect(streetMatch(p('Sector 5'), 'Sector 5'), 2);
  });
}
