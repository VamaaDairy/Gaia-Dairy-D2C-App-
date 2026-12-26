import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/form_parts.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/screens/address_picker_screen.dart';
import 'package:gaia_shop/screens/addresses_screen.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The pin always belongs to the address the customer entered, also when that is not where they are standing.

// where the customer stands, and where they want the milk: about 10 km apart
const _here = (21.2564, 81.5795);
const _shankar = {'title': 'Shankar Nagar', 'address': 'Shankar Nagar, Raipur, Chhattisgarh, 492004, India', 'lat': 21.2516, 'lng': 81.6729};
const _hereName = 'AIIMS Campus, Tatibandh, Raipur, Chhattisgarh, 492099, India';

class _Gps extends GeolocatorPlatform {
  Completer<Position> answer = Completer<Position>();

  void found() => answer.complete(Position(
      latitude: _here.$1, longitude: _here.$2, timestamp: DateTime(2026), accuracy: 5, altitude: 0, altitudeAccuracy: 0, heading: 0, headingAccuracy: 0, speed: 0, speedAccuracy: 0));

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => LocationPermission.whileInUse;
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) => answer.future;
}

late _Gps _gps;
Map<String, dynamic>? _saved;
List<Map<String, dynamic>> _places = const [_shankar];

/// Holds back the name of the place where the customer stands, until completed.
Completer<void>? _slowName;

Future<ProviderContainer> _app(WidgetTester t, Widget home) async {
  _saved = null;
  GeolocatorPlatform.instance = _gps = _Gps(); // here, not in setUp: its future has to belong to the test's own clock
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final server = MockClient((req) async {
    final path = req.url.path.replaceFirst('/api/shop', '');
    if (path == '/geo/reverse') {
      final here = req.url.queryParameters['lat'] == '${_here.$1}';
      if (here && _slowName != null) await _slowName!.future;
      return http.Response(jsonEncode(here ? {'address': _hereName, 'pincode': '492099'} : {'address': _shankar['address'], 'pincode': '492004'}), 200);
    }
    if (req.method == 'POST' && path == '/customer/addresses') _saved = jsonDecode(req.body) as Map<String, dynamic>;
    return http.Response(
        jsonEncode(switch (path) {
          '/geo/autocomplete' => {'suggestions': _places},
          '/geo/config' => {'enabled': false},
          _ => {'addresses': []},
        }),
        200);
  });
  t.view.physicalSize = const Size(390 * 3, 1400 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    vaultProvider.overrideWithValue(TokenVault.memory({TokenVault.customer: 'c' * 64})),
    apiProvider.overrideWithValue(Api(client: server, base: 'http://test')),
  ]);
  addTearDown(c.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: MaterialApp(theme: buildTheme(), home: home)));
  await _settle(t);
  return c;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder _in(String label) => find.widgetWithText(TextField, label);

Future<void> _type(WidgetTester t, String label, String text) async {
  await t.enterText(_in(label), text);
  await _settle(t);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await _settle(t);
}

Finder get _save => find.text('Save address');
Finder get _yes => find.text('Yes, this is right');

/// The map screen, and what it gives back.
class _Opener extends StatelessWidget {
  const _Opener();
  static PickedLocation? got;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: TextButton(
          onPressed: () async => got = await Navigator.of(context).push<PickedLocation>(MaterialPageRoute(builder: (_) => const AddressPickerScreen())),
          child: const Text('open'),
        ),
      );
}

Future<void> _openMap(WidgetTester t) async {
  _Opener.got = null;
  await _app(t, const _Opener());
  await _tap(t, find.text('open'));
}

Future<void> _searchAndPick(WidgetTester t) async {
  await t.enterText(find.byType(TextField), 'Shankar');
  await _settle(t);
  await _tap(t, find.text('Shankar Nagar'));
}

void main() {
  setUp(() {
    _places = const [_shankar];
    _slowName = null;
  });

  group('address form', () {
    testWidgets('another street typed after "Use my current location" does not keep the pin where the customer stands', (t) async {
      await _app(t, const AddressFormScreen());
      _gps.found();
      await _tap(t, find.text('Use my current location'));
      expect(find.text('Your current location'), findsOneWidget);
      await _type(t, 'Street, society or colony', 'Shankar Nagar');
      await _type(t, 'Pincode', '492004');
      await _type(t, 'Flat / house no.', '12');
      expect(find.text('Your current location'), findsNothing);
      await _tap(t, _save);
      if (_yes.evaluate().isNotEmpty) {
        await _tap(t, _yes);
        await _tap(t, _save);
      }
      expect(_saved, isNotNull);
      expect((_saved!['lat'], _saved!['lng']), (21.2516, 81.6729));
    });

    testWidgets('a detail added to the street keeps the exact current location', (t) async {
      await _app(t, const AddressFormScreen());
      _gps.found();
      await _tap(t, find.text('Use my current location'));
      await _type(t, 'Street, society or colony', 'Lane 4, Sharma Gali, Tatibandh');
      await _type(t, 'Flat / house no.', '12');
      await _tap(t, _save);
      expect((_saved?['lat'], _saved?['lng']), _here);
    });

    testWidgets('the current location is asked about when the street already typed is another place', (t) async {
      await _app(t, const AddressFormScreen());
      await _type(t, 'Street, society or colony', 'Shankar Nagar');
      await _type(t, 'Pincode', '492004');
      _gps.found();
      await _tap(t, find.text('Use my current location'));
      await _type(t, 'Flat / house no.', '12');
      await _tap(t, _save);
      expect(_saved, isNull);
      await _tap(t, _yes);
      await _tap(t, _save);
      expect((_saved?['lat'], _saved?['lng']), _here);
    });

    testWidgets('a pin found from typed text is saved only once the customer says it is right', (t) async {
      await _app(t, const AddressFormScreen());
      await _type(t, 'Street, society or colony', 'Shankar Nagar');
      await _type(t, 'Pincode', '492004');
      await _type(t, 'Flat / house no.', '12');
      expect(find.text('Is this the right place?'), findsOneWidget);
      await _tap(t, _save);
      expect(_saved, isNull);
      await _tap(t, _yes);
      // other text: asked again
      await _type(t, 'Street, society or colony', 'Shankar Nagar Road');
      await _type(t, 'Flat / house no.', '14');
      expect(_yes, findsOneWidget);
      await _tap(t, _yes);
      await _tap(t, _save);
      expect((_saved?['lat'], _saved?['lng']), (21.2516, 81.6729));
    });

    testWidgets('a suggestion the customer picked needs no extra tap', (t) async {
      await _app(t, const AddressFormScreen());
      await _type(t, 'Street, society or colony', 'Shankar');
      await _tap(t, find.text('Shankar Nagar'));
      await _type(t, 'Flat / house no.', '12');
      expect(_yes, findsNothing);
      await _tap(t, _save);
      expect((_saved?['lat'], _saved?['lng']), (21.2516, 81.6729));
    });
  });

  group('typed address lookup', () {
    Future<PickedLocation?> look(WidgetTester t, String street, String pincode, List<Map<String, dynamic>> places) async {
      final c = await _app(t, const SizedBox());
      _places = places;
      return autoSpot(c.read(apiProvider), street: street, landmark: '', pincode: pincode);
    }

    testWidgets('a place with another pincode is not used', (t) async {
      expect(
          await look(t, 'Ganesh Vatika', '492001', const [
            {'title': 'Chintaman Ganesh Vatika', 'address': 'Chintaman Ganesh Vatika, Old Dhamtari Rd, Chhattisgarh, 493661, India', 'lat': 21.1113, 'lng': 81.6672}
          ]),
          isNull);
    });

    testWidgets('a place that shares only one word of the street is not used', (t) async {
      expect(
          await look(t, 'Shanti Kunj Society', '492001', const [
            {'title': 'New Shanti Nagar', 'address': 'New Shanti Nagar, Raipur, Chhattisgarh, 492001, India', 'lat': 21.2494, 'lng': 81.6538}
          ]),
          isNull);
    });

    testWidgets('the whole name with the same or no pincode is used', (t) async {
      expect((await look(t, 'Shankar Nagar', '492004', const [_shankar]))?.lat, 21.2516);
      expect(
          (await look(t, 'Shankar Nagar', '492004', const [
            {'title': 'Shankar Nagar', 'address': 'Shankar Nagar, Raipur, Chhattisgarh, India', 'lat': 21.25, 'lng': 81.67}
          ]))
              ?.lat,
          21.25);
    });
  });

  group('map screen', () {
    testWidgets('a late GPS answer does not move a place that was picked meanwhile', (t) async {
      await _openMap(t);
      await _searchAndPick(t);
      _gps.found();
      await _settle(t);
      await _tap(t, find.text('Confirm location'));
      expect((_Opener.got?.lat, _Opener.got?.lng), (21.2516, 81.6729));
    });

    testWidgets('the same when "Current location" was tapped before picking', (t) async {
      await _openMap(t);
      await _tap(t, find.text('Current location'));
      await _searchAndPick(t);
      _gps.found();
      await _settle(t);
      await _tap(t, find.text('Confirm location'));
      expect((_Opener.got?.lat, _Opener.got?.lng), (21.2516, 81.6729));
    });

    testWidgets('a late address of the old place does not replace the new one', (t) async {
      _slowName = Completer<void>();
      await _openMap(t);
      _gps.found();
      await _settle(t);
      await _searchAndPick(t);
      _slowName!.complete();
      await _settle(t);
      await _tap(t, find.text('Confirm location'));
      expect((_Opener.got?.lat, _Opener.got?.lng), (21.2516, 81.6729));
    });

    testWidgets('"Current location" still works after a place was picked', (t) async {
      await _openMap(t);
      await _searchAndPick(t);
      _gps.found();
      await _tap(t, find.text('Current location'));
      await _tap(t, find.text('Confirm location'));
      expect((_Opener.got?.lat, _Opener.got?.lng), _here);
    });
  });
}
