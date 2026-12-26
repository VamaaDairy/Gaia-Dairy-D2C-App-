import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../models.dart';
import 'account.dart';
import 'core.dart';

/// The menu and the home banners.
///
/// Persisted: the last menu is kept on the phone and shown the moment the app opens - no
/// spinner, no waiting on the network. Fresh data is then fetched quietly with an ETag, so an
/// unchanged menu costs a few bytes (304) instead of the whole list. It is only fetched again
/// when it is older than [staleAfter], or when the customer pulls to refresh.
class CatalogData {
  const CatalogData({this.catalog, this.banners = const [], this.offers = const [], this.loading = false, this.error, this.fetchedAt});
  final Catalog? catalog;
  final List<ShopBanner> banners;

  /// The offers running now (Dashboard: Marketing > Offers), highest priority first.
  final List<Offer> offers;

  /// The offers that put a ribbon on this product (first = the one shown).
  List<Offer> offersFor(Product p) => [for (final o in offers) if (o.covers(p)) o];

  Offer? offerById(int id) {
    for (final o in offers) {
      if (o.id == id) return o;
    }
    return null;
  }

  /// The products an offer is about (on sale ones first); a whole-order offer: none.
  List<Product> productsOf(Offer o) {
    final l = [for (final p in products) if (o.covers(p)) p];
    l.sort((a, b) => (a.available == b.available) ? 0 : (a.available ? -1 : 1));
    return l;
  }

  /// True only while there is nothing to show yet (first ever open); background refreshes don't set it.
  final bool loading;
  final String? error;
  final DateTime? fetchedAt;

  DeliveryRule get rule => catalog?.rule ?? const DeliveryRule();
  List<Product> get products => catalog?.products ?? const [];
  List<MenuCategory> get categories => catalog?.categories ?? const [];

  Product? bySku(String sku) {
    for (final p in products) {
      if (p.sku == sku) return p;
    }
    return null;
  }

  CatalogData copyWith({Object? catalog = keep, List<ShopBanner>? banners, List<Offer>? offers, bool? loading, Object? error = keep, DateTime? fetchedAt}) => CatalogData(
        catalog: identical(catalog, keep) ? this.catalog : catalog as Catalog?,
        banners: banners ?? this.banners,
        offers: offers ?? this.offers,
        loading: loading ?? this.loading,
        error: identical(error, keep) ? this.error : error as String?,
        fetchedAt: fetchedAt ?? this.fetchedAt,
      );
}

final catalogProvider = NotifierProvider<CatalogStore, CatalogData>(CatalogStore.new);

class CatalogStore extends Notifier<CatalogData> {
  static const staleAfter = Duration(minutes: 5);
  static const _menuKey = 'gaia_catalog_v1';
  static const _menuTagKey = 'gaia_catalog_etag_v1';
  static const _bannersKey = 'gaia_banners_v1';
  static const _bannersTagKey = 'gaia_banners_etag_v1';
  static const _offersKey = 'gaia_offers_v1';
  static const _offersTagKey = 'gaia_offers_etag_v1';

  bool _busy = false;

  /// Asked to load again while loading: done as soon as this one ends.
  bool _again = false;

  String? get _token => ref.read(accountProvider.notifier).token;

  /// The menu's prices belong to whoever is signed in. Signing in fetches theirs; signing out also takes the menu
  /// they saw off the phone, so the next person never sees it.
  void _accountChanged(bool? was, bool now) {
    if (was == true && !now) {
      ref.read(prefsProvider)
        ..remove(_menuKey)
        ..remove(_menuTagKey);
      state = CatalogData(banners: state.banners, offers: state.offers);
    }
    load(force: true);
  }

  @override
  CatalogData build() {
    ref.listen(accountProvider.select((a) => a.signedIn), _accountChanged);
    // restore what the phone had last time, synchronously: the menu is on screen immediately
    final prefs = ref.read(prefsProvider);
    Catalog? catalog;
    List<ShopBanner>? banners;
    List<Offer>? offers;
    try {
      final raw = prefs.getString(_offersKey);
      if (raw != null) offers = ref.read(apiProvider).parseOffers(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {}
    try {
      final raw = prefs.getString(_menuKey);
      if (raw != null) catalog = Catalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {}
    try {
      final raw = prefs.getString(_bannersKey);
      if (raw != null) banners = ref.read(apiProvider).parseBanners(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {}
    return CatalogData(catalog: catalog, banners: banners ?? (catalog == null ? const [] : defaultBanners), offers: offers ?? const []);
  }

  bool get _fresh => state.fetchedAt != null && DateTime.now().difference(state.fetchedAt!) < staleAfter;

  /// Brings the menu up to date. Does nothing while it is fresh, unless [force] (pull to refresh).
  Future<void> load({bool force = false}) async {
    await Future<void>.delayed(Duration.zero); // never change state in the middle of a build
    if (!ref.mounted) return;
    if (_busy) {
      _again = _again || force;
      return;
    }
    if (!force && _fresh && state.catalog != null) return;
    _busy = true;
    final firstTime = state.catalog == null;
    if (firstTime) state = state.copyWith(loading: true, error: null);
    final api = ref.read(apiProvider);
    final prefs = ref.read(prefsProvider);
    final token = _token;
    try {
      // both at once; banners are extra, so their failure never blocks the menu
      final bannersCall = api.fetchFresh('/banners', etag: state.banners.isEmpty ? null : prefs.getString(_bannersTagKey)).then<Object?>((v) => v, onError: (_) => null);
      final offersCall = api.fetchFresh('/offers', etag: state.offers.isEmpty ? null : prefs.getString(_offersTagKey)).then<Object?>((v) => v, onError: (_) => null);
      final menu = await api.fetchFresh('/catalog?all=1', etag: firstTime ? null : prefs.getString(_menuTagKey), token: token);
      // signed in or out meanwhile: these prices are not this person's
      if (_token != token) {
        _again = true;
        return;
      }
      var next = state;
      if (!menu.unchanged && menu.raw != null) {
        next = next.copyWith(catalog: Catalog.fromJson(jsonDecode(menu.raw!) as Map<String, dynamic>));
        await prefs.setString(_menuKey, menu.raw!);
        if (menu.etag != null) await prefs.setString(_menuTagKey, menu.etag!);
      }
      final b = await bannersCall;
      if (b is ({String? raw, String? etag, bool unchanged}) && !b.unchanged && b.raw != null) {
        next = next.copyWith(banners: api.parseBanners(jsonDecode(b.raw!) as Map<String, dynamic>));
        await prefs.setString(_bannersKey, b.raw!);
        if (b.etag != null) await prefs.setString(_bannersTagKey, b.etag!);
      } else if (b == null && next.banners.isEmpty) {
        next = next.copyWith(banners: defaultBanners); // older backend without banners
      }
      final o = await offersCall;
      if (o is ({String? raw, String? etag, bool unchanged}) && !o.unchanged && o.raw != null) {
        try {
          next = next.copyWith(offers: api.parseOffers(jsonDecode(o.raw!) as Map<String, dynamic>));
          await prefs.setString(_offersKey, o.raw!);
          if (o.etag != null) await prefs.setString(_offersTagKey, o.etag!);
        } catch (_) {}
      }
      if (_token != token) {
        _again = true;
        return;
      }
      state = next.copyWith(loading: false, error: null, fetchedAt: DateTime.now());
    } on ApiException catch (e) {
      // with a saved menu on screen, a failed refresh is not worth an error page
      state = state.copyWith(loading: false, error: state.catalog == null ? e.message : null);
    } catch (_) {
      state = state.copyWith(loading: false, error: state.catalog == null ? 'Something went wrong. Please try again.' : null);
    } finally {
      _busy = false;
      if (_again) {
        _again = false;
        unawaited(load(force: true));
      }
    }
  }
}
