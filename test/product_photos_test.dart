import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/local.dart'; // ignore: depend_on_referenced_packages
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'; // ignore: depend_on_referenced_packages
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/models.dart';
import 'package:gaia_shop/screens/product_screen.dart';
import 'package:gaia_shop/store/core.dart';
import 'package:gaia_shop/theme.dart';
import 'package:gaia_shop/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Product photos: the next one is fetched before it is swiped to, and a damaged copy on the phone is fetched again.

final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

/// The photos saved on the phone. [damaged] ones cannot be read until they are removed and fetched again.
class _Saved extends Fake implements BaseCacheManager {
  _Saved(this.dir);
  final io.Directory dir;
  final asked = <String>[], removed = <String>[];
  final damaged = <String>{};
  bool alwaysDamaged = false;

  @override
  Stream<FileResponse> getFileStream(String url, {String? key, Map<String, String>? headers, bool withProgress = false}) {
    asked.add(url);
    final bad = alwaysDamaged || damaged.contains(url);
    final f = const LocalFileSystem().file('${dir.path}/${asked.length}.png')..writeAsBytesSync(bad ? Uint8List(64) : _png);
    return Stream.value(FileInfo(f, FileSource.Cache, DateTime(2100), url));
  }

  @override
  Future<void> removeFile(String key) async {
    removed.add(key);
    damaged.remove(key);
  }
}

late _Saved _saved;

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15))); // files are read for real
    await t.pump(const Duration(milliseconds: 100));
  }
}

const _front = 'http://test/front.png', _back = 'http://test/back.png', _third = 'http://test/third.png';

Future<void> _open(WidgetTester t) async {
  final json = {'sku': '1', 'name': 'Gaia Peda', 'category': 'Desserts', 'subCategory': '', 'size': '200 g', 'mrp': 100, 'price': 100, 'description': null, 'image': _front, 'images': [_front, _back, _third]};
  SharedPreferences.setMockInitialValues({
    'gaia_catalog_v1': jsonEncode({'shop': {'deliveryFee': 0, 'freeDeliveryAbove': 0}, 'categories': [{'name': 'Desserts', 'count': 1}], 'products': [json]}),
  });
  final prefs = await SharedPreferences.getInstance();
  await t.pumpWidget(ProviderScope(
    overrides: [prefsProvider.overrideWithValue(prefs)],
    child: MaterialApp(theme: buildTheme(), home: ProductScreen(product: Product.fromJson(json))),
  ));
  await _settle(t);
}

void main() {
  setUp(() {
    final dir = io.Directory.systemTemp.createTempSync('photos');
    CachedNetworkImageProvider.defaultCacheManager = _saved = _Saved(dir);
    addTearDown(() {
      PaintingBinding.instance.imageCache.clear();
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });
  });

  testWidgets('the back photo is fetched as soon as the product opens, the one after it when it is needed next', (t) async {
    await _open(t);
    expect(_saved.asked, contains(_front));
    expect(_saved.asked, contains(_back));
    expect(_saved.asked, isNot(contains(_third)));
    await t.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await _settle(t);
    expect(_saved.asked, contains(_third));
  });

  Future<void> photo(WidgetTester t) async {
    await t.pumpWidget(const MaterialApp(home: Center(child: ProductImage(url: _front, size: 100))));
    await _settle(t);
  }

  // the logo stands in for a photo that cannot be shown
  final logo = find.byWidgetPredicate((w) => w is Image && w.image is AssetImage);

  testWidgets('a photo whose saved copy is damaged is fetched again and shown', (t) async {
    _saved.damaged.add(_front);
    await photo(t);
    expect(_saved.removed, [_front]);
    expect(_saved.asked, [_front, _front]);
    expect(logo, findsNothing);
  });

  testWidgets('a photo that stays unreadable is tried only twice, then the logo shows', (t) async {
    _saved.alwaysDamaged = true;
    await photo(t);
    expect(_saved.asked, [_front, _front]);
    expect(logo, findsOneWidget);
  });

  testWidgets('a good photo is not fetched again', (t) async {
    await photo(t);
    expect(_saved.asked, [_front]);
    expect(_saved.removed, isEmpty);
    expect(logo, findsNothing);
  });
}
