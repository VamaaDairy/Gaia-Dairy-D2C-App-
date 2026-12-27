import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/store/account.dart';
import 'package:gaia_shop/store/catalog.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The menu is fetched as the signed-in customer (the server gives each their own prices), again on signing in and out,
/// and one person's prices never stay on the phone for the next.
void main() {
  final asked = <String?>[];
  Completer<void>? hold;
  setUp(() {
    asked.clear();
    hold = null;
  });

  Future<ProviderContainer> box({Map<String, Object> saved = const {}}) async {
    SharedPreferences.setMockInitialValues(saved);
    final prefs = await SharedPreferences.getInstance();
    final server = MockClient((req) async {
      final auth = req.headers['authorization'];
      switch (req.url.path) {
        case '/api/shop/catalog':
          asked.add(auth);
          final price = auth == 'Bearer bulk' ? 45 : 60;
          if (hold != null) await hold!.future;
          return http.Response(
              jsonEncode({
                'shop': {'deliveryFee': 0, 'freeDeliveryAbove': 0},
                'categories': [{'name': 'Milk', 'count': 1}],
                'products': [{'sku': 'M', 'name': 'Milk', 'category': 'Milk', 'subCategory': '', 'size': null, 'mrp': 60, 'price': price, 'description': null, 'image': null}],
              }),
              200,
              headers: {'etag': '"$price"'});
        case '/api/shop/customer/login':
          return http.Response(jsonEncode({'token': 'bulk', 'customer': {'name': 'Asha', 'phone': '9876543210', 'address': 'x'}}), 200);
        case '/api/shop/customer/orders':
          return http.Response(jsonEncode({'orders': []}), 200);
      }
      return http.Response('{}', 200);
    });
    final c = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      vaultProvider.overrideWithValue(TokenVault.memory()),
      apiProvider.overrideWithValue(Api(client: server, base: 'http://x')),
    ]);
    addTearDown(c.dispose);
    c.listen(catalogProvider, (_, __) {});
    return c;
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));
  double? price(ProviderContainer c) => c.read(catalogProvider).bySku('M')?.price;

  test('signing in fetches the customer\'s own prices; signing out goes back to the normal ones', () async {
    final c = await box();
    await c.read(catalogProvider.notifier).load();
    expect(price(c), 60);
    await c.read(accountProvider.notifier).signIn('9876543210', '12345');
    await settle();
    expect(price(c), 45);
    expect(asked, [null, 'Bearer bulk']);

    hold = Completer<void>(); // the network is slow: what they saw is already gone
    final out = c.read(accountProvider.notifier).signOut();
    await settle();
    expect(price(c), null);
    expect(c.read(prefsProvider).getString('gaia_catalog_v1'), null);
    hold!.complete();
    await out;
    await settle();
    expect(price(c), 60);
    expect(asked.last, null);
  });

  test('prices still on their way when the customer signs out are not kept', () async {
    final c = await box();
    await c.read(accountProvider.notifier).signIn('9876543210', '12345');
    await settle();
    hold = Completer<void>();
    final loading = c.read(catalogProvider.notifier).load(force: true);
    await settle();
    await c.read(accountProvider.notifier).signOut();
    await settle();
    hold!.complete();
    hold = null;
    await loading;
    await settle();
    expect(price(c), 60);
    expect(c.read(prefsProvider).getString('gaia_catalog_v1'), contains('"price":60'));
  });
}
