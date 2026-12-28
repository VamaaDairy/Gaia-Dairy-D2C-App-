import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:http/http.dart' as http;

import 'config.dart';
import 'models.dart';

/// A problem the user can read: the server's message, plus per-field messages for the form.
class ApiException implements Exception {
  ApiException(this.message, {this.fields = const {}, this.code});
  final String message;
  final Map<String, String> fields;

  /// A machine-readable reason, e.g. 'autopay_required'.
  final String? code;

  @override
  String toString() => message;
}

/// The dashboard backend's /api/shop endpoints.
class Api {
  Api({http.Client? client, String base = apiBase}) : _http = client ?? http.Client(), _base = base;

  final http.Client _http;
  final String _base;

  static const _timeout = Duration(seconds: 20);
  static const _json = {'content-type': 'application/json'};

  Uri _u(String path) => Uri.parse('$_base/api/shop$path');

  Future<Catalog> catalog() async => Catalog.fromJson(await _send(() => _http.get(_u('/catalog'))));

  /// GET a shop endpoint, skipping the download when what the phone has is still current:
  /// with [etag] the server answers 304 (no body) if nothing changed. [token]: the signed-in customer, when the answer is theirs.
  Future<({String? raw, String? etag, bool unchanged})> fetchFresh(String path, {String? etag, String? token}) async {
    final http.Response r;
    try {
      r = await _http.get(_u(path), headers: {if (etag != null) 'if-none-match': etag, if (token != null) 'authorization': 'Bearer $token'}).timeout(_timeout);
    } on TimeoutException {
      throw ApiException('The server is taking too long. Please try again.');
    } catch (_) {
      throw ApiException('Could not reach the server. Check your internet connection.');
    }
    if (r.statusCode == 304) return (raw: null, etag: etag, unchanged: true);
    if (r.statusCode < 200 || r.statusCode >= 300) throw ApiException('Something went wrong (${r.statusCode}). Please try again.');
    return (raw: utf8.decode(r.bodyBytes), etag: r.headers['etag'], unchanged: false);
  }

  List<ShopBanner> parseBanners(Map<String, dynamic> j) =>
      ((j['banners'] as List?) ?? []).map((e) => ShopBanner.fromJson(e as Map<String, dynamic>, base: _base)).toList();

  List<Offer> parseOffers(Map<String, dynamic> j) => [for (final e in (j['offers'] as List?) ?? const []) Offer.fromJson(e as Map<String, dynamic>)];

  /// The cart as the order will be priced: offers, free items, delivery, total. [token] (optional) lets the
  /// server check the customer's own limits and first-order offers.
  Future<CartQuote> quote(List<CartLine> lines, {String? code, String? token}) async => CartQuote.fromJson(await _send(() => _http.post(
        _u('/cart/quote'),
        headers: {..._json, if (token != null) 'authorization': 'Bearer $token'},
        body: jsonEncode({'lines': [for (final l in lines) {'sku': l.sku, 'qty': l.qty}], if (code != null && code.isNotEmpty) 'code': code}),
      )));

  /// The home-screen carousel, highest priority first.
  Future<List<ShopBanner>> banners() async {
    final j = await _send(() => _http.get(_u('/banners')));
    return ((j['banners'] as List?) ?? []).map((e) => ShopBanner.fromJson(e as Map<String, dynamic>, base: _base)).toList();
  }

  /// Can this address get deliveries? null when yes; otherwise the reason to show. Orders are taken only in Raipur
  /// and a few km around it - anyone can still browse.
  Future<String?> deliveryArea(Customer c) async {
    final j = await _send(() => _http.post(_u('/area'), headers: _json, body: jsonEncode({'lat': c.lat, 'lng': c.lng, 'pincode': c.pincode.isEmpty ? null : c.pincode})));
    return j['ok'] == true ? null : (j['message'] as String? ?? 'We do not deliver to this address yet.');
  }

  /// Places an order for the signed-in customer ([token] from sign-in; the backend requires it).
  Future<Order> placeOrder({
    required String token,
    required Customer customer,
    String? notes,
    required List<CartLine> lines,
    bool payOnline = false,
    bool payWallet = false,
    String? code,
    int? addressId,
  }) async {
    final body = jsonEncode({
      // online: the order waits for its payment (startPayment) before it reaches the team;
      // wallet: paid at once from the Gaia wallet (the server refuses it when the balance is short)
      'paymentMethod': payWallet ? 'wallet' : payOnline ? 'online' : 'cod',
      'name': customer.name,
      'phone': customer.phone,
      'address': customer.address,
      'pincode': customer.pincode.isEmpty ? null : customer.pincode,
      'lat': customer.lat,
      'lng': customer.lng,
      // one of the saved addresses: the server reads it from the account
      if (addressId != null) 'addressId': addressId,
      'notes': (notes == null || notes.trim().isEmpty) ? null : notes.trim(),
      // only what was chosen: the server looks the prices up itself
      'lines': [for (final l in lines) {'sku': l.sku, 'qty': l.qty}],
      // a coupon the customer applied; offers without a code are applied by the server by themselves
      if (code != null && code.isNotEmpty) 'code': code,
    });
    return Order.fromJson(await _send(() => _http.post(_u('/orders'), headers: {..._json, 'authorization': 'Bearer $token'}, body: body)));
  }

  Future<Order> order(String accessKey) async => Order.fromJson(await _send(() => _http.get(_u('/orders/$accessKey'))));

  /// A new Easebuzz payment for an order awaiting payment: the key and mode to open the checkout with.
  Future<({String accessKey, String mode})> startPayment(String token, String accessKey) async {
    final j = await _send(() => _http.post(_u('/orders/$accessKey/pay'), headers: {..._json, 'authorization': 'Bearer $token'}));
    return (accessKey: j['accessKey'] as String, mode: (j['mode'] as String?) ?? 'production');
  }

  /// Asks the server to check the payment with Easebuzz (never trusting the phone) and returns the order.
  Future<Order> checkPayment(String accessKey) async => Order.fromJson(await _send(() => _http.post(_u('/orders/$accessKey/payment'), headers: _json)));

  /// Pay in cash after all: an order awaiting payment is placed as cash on delivery.
  Future<Order> payInCash(String token, String accessKey) async =>
      Order.fromJson(await _send(() => _http.post(_u('/orders/$accessKey/cash'), headers: {..._json, 'authorization': 'Bearer $token'})));

  /// Rate the delivery partner of a delivered order: 1-5 stars and an optional note.
  Future<Order> rateDelivery(String accessKey, int stars, String note) async =>
      Order.fromJson(await _send(() => _http.post(_u('/orders/$accessKey/rating'), headers: _json, body: jsonEncode({'stars': stars, 'note': note}))));

  /// A tip for the delivery partner, paid online only: opens the Easebuzz checkout, and [checkTip] says whether it was paid.
  Future<({String accessKey, String mode})> tip(String token, String accessKey, int amount) async {
    final j = await _send(() => _http.post(_u('/orders/$accessKey/tip'), headers: _bearer(token), body: jsonEncode({'amount': amount})));
    return (accessKey: j['accessKey'] as String, mode: (j['mode'] as String?) ?? 'production');
  }

  /// The order, after the server asked Easebuzz how the tip went (never trusting the phone).
  Future<Order> checkTip(String token, String accessKey) async =>
      Order.fromJson((await _send(() => _http.post(_u('/orders/$accessKey/tip/check'), headers: _bearer(token))))['order'] as Map<String, dynamic>);

  Future<List<Order>> orders(List<String> accessKeys) async {
    if (accessKeys.isEmpty) return [];
    final j = await _send(() => _http.post(_u('/orders/lookup'), headers: _json, body: jsonEncode({'keys': accessKeys})));
    return ((j['orders'] as List?) ?? []).map((e) => Order.fromJson(e as Map<String, dynamic>)).toList();
  }

  // ---- customer sign-in (mobile number + 5-digit PIN) ----

  /// [signUp] creates the account (needs [name]; refused if the number already has one),
  /// otherwise signs in to an existing one. Returns the session token and the saved account.
  /// Creating an account also needs [otp], the SMS code sent to the number by [sendOtp].
  /// [details]: the sign-up form - { firstName, lastName, dob?, anniversary?, address: { houseNo, street, landmark?, pincode, lat, lng } }.
  Future<({String token, Customer customer})> customerLogin(String phone, String pin, {String name = '', bool signUp = false, String otp = '', Map<String, dynamic>? details}) async {
    final j = await _send(() => _http.post(_u('/customer/login'),
        headers: _json, body: jsonEncode({'phone': phone, 'pin': pin, 'name': name, 'mode': signUp ? 'signup' : 'signin', if (otp.isNotEmpty) 'otp': otp, if (details != null) 'details': details})));
    return (token: j['token'] as String, customer: Customer.fromJson(j['customer'] as Map<String, dynamic>));
  }

  /// Texts a 6-digit code to [phone]: [reset] for a forgotten PIN (the number must have an account),
  /// otherwise to confirm the number of a new account (it must not have one). Returns seconds until a resend is allowed.
  Future<int> sendOtp(String phone, {required bool reset}) async {
    final j = await _send(() => _http.post(_u('/customer/otp'), headers: _json, body: jsonEncode({'phone': phone, 'purpose': reset ? 'reset' : 'signup'})));
    return (j['resendAfter'] as num?)?.toInt() ?? 30;
  }

  /// Confirms the SMS code right away, before a PIN is chosen (the step that sets the PIN uses it up).
  Future<void> checkOtp(String phone, String otp, {required bool reset}) async {
    await _send(() => _http.post(_u('/customer/otp/check'), headers: _json, body: jsonEncode({'phone': phone, 'otp': otp, 'purpose': reset ? 'reset' : 'signup'})));
  }

  /// Sets a new PIN once the SMS [otp] checks out; signs in on this phone and every other phone is signed out.
  Future<({String token, Customer customer})> customerResetPin(String phone, String otp, String pin) async {
    final j = await _send(() => _http.post(_u('/customer/reset-pin'), headers: _json, body: jsonEncode({'phone': phone, 'otp': otp, 'pin': pin})));
    return (token: j['token'] as String, customer: Customer.fromJson(j['customer'] as Map<String, dynamic>));
  }

  /// Ends this phone's session (other phones stay signed in). Best effort.
  Future<void> customerLogout(String token) async {
    try {
      await _http.post(_u('/customer/logout'), headers: {'authorization': 'Bearer $token'}).timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  /// The signed-in account, with the address it last ordered to.
  Future<Customer> customerMe(String token) async {
    final j = await _send(() => _http.get(_u('/customer/me'), headers: {'authorization': 'Bearer $token'}));
    return Customer.fromJson(j['customer'] as Map<String, dynamic>);
  }

  /// Changes the account's name and/or saved delivery address; returns the account as saved.
  Future<Customer> customerUpdate(String token, Map<String, dynamic> changes) async {
    final j = await _send(() => _http.patch(_u('/customer/me'), headers: _bearer(token), body: jsonEncode(changes)));
    return Customer.fromJson(j['customer'] as Map<String, dynamic>);
  }

  List<SavedAddress> _book(Map<String, dynamic> j) => [for (final a in (j['addresses'] as List?) ?? const []) SavedAddress.fromJson(a as Map<String, dynamic>)];

  /// The customer's saved addresses, the main one first.
  Future<List<SavedAddress>> addresses(String token) async => _book(await _send(() => _http.get(_u('/customer/addresses'), headers: _bearer(token))));

  /// Saves a new address, or changes [id]. Returns it and the whole list.
  Future<({SavedAddress saved, List<SavedAddress> all})> saveAddress(String token, Map<String, dynamic> body, {int? id}) async {
    final j = await _send(() => id == null
        ? _http.post(_u('/customer/addresses'), headers: _bearer(token), body: jsonEncode(body))
        : _http.put(_u('/customer/addresses/$id'), headers: _bearer(token), body: jsonEncode(body)));
    return (saved: SavedAddress.fromJson(j['address'] as Map<String, dynamic>), all: _book(j));
  }

  Future<List<SavedAddress>> removeAddress(String token, int id) async => _book(await _send(() => _http.delete(_u('/customer/addresses/$id'), headers: _bearer(token))));

  /// Where every subscription delivery goes, and the instructions for the delivery partner.
  Future<void> setSubscriptionDelivery(String token, {int? addressId, String? notes}) async {
    await _send(() => _http.put(_u('/subscriptions/delivery'),
        headers: _bearer(token), body: jsonEncode({if (addressId != null) 'addressId': addressId, if (notes != null) 'notes': notes.trim()})));
  }

  Future<List<Order>> customerOrders(String token) async {
    final j = await _send(() => _http.get(_u('/customer/orders'), headers: {'authorization': 'Bearer $token'}));
    return ((j['orders'] as List?) ?? []).map((e) => Order.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Every order from [from] to [to] (both included), oldest first, for an invoice. A server too old to
  /// understand dates would answer with just the latest orders, which would make a wrong bill: that is refused.
  Future<List<Order>> customerOrdersBetween(String token, DateTime from, DateTime to) async {
    String day(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final j = await _send(() => _http.get(_u('/customer/orders').replace(queryParameters: {'from': day(from), 'to': day(to)}), headers: {'authorization': 'Bearer $token'}));
    if (j['from'] == null) throw ApiException('Invoices are not available just yet. Please try again later.');
    return ((j['orders'] as List?) ?? []).map((e) => Order.fromJson(e as Map<String, dynamic>)).toList();
  }

  // ---- subscriptions (signed-in customer) ----

  /// Tells the backend which phone to push to for this signed-in session ([token] is a customer
  /// or rider sign-in token; the server knows which). Best effort.
  Future<void> registerPushToken(String token, String pushToken) async {
    try {
      await _http
          .post(_u('/push/register'), headers: _bearer(token), body: jsonEncode({'token': pushToken, 'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android'}))
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  /// The signed-in customer's photos of the delivery spot, newest first: each { id, at, url }.
  Future<List<Map<String, dynamic>>> deliverySpotPhotos(String token) async =>
      ((await _send(() => _http.get(_u('/customer/photo'), headers: _bearer(token))))['photos'] as List? ?? const []).cast<Map<String, dynamic>>();

  /// Adds a photo of the delivery spot (base64 JPEG). Kept on Gaia's server in the customer's own folder.
  Future<void> addDeliverySpotPhoto(String token, String base64Jpeg) async {
    await _send(() => _http.post(_u('/customer/photo'), headers: _bearer(token), body: jsonEncode({'image': base64Jpeg})).timeout(const Duration(seconds: 60)));
  }

  /// Full URL of a backend path, e.g. a photo, and the headers to open it with.
  String absoluteUrl(String path) => '$_base$path';
  Map<String, String> authHeaders(String token) => {'authorization': 'Bearer $token'};

  Map<String, String> _bearer(String token) => {..._json, 'authorization': 'Bearer $token'};

  /// Raw JSON (kept on the phone as-is) for [days] days from [from].
  Future<String> subscriptionsRaw(String token, DateTime from, int days) async {
    final j = await _send(() => _http.get(_u('/subscriptions').replace(queryParameters: {'from': ymd(from), 'days': '$days'}), headers: _bearer(token)));
    return jsonEncode(j);
  }

  /// [period]: how long each payment covers (null keeps the customer's last choice). Returns the subscription and,
  /// when autopay is not on yet, the page (UPI app) where the first payment is made.
  /// [payBy]: "wallet" pays each delivery from the Gaia wallet, "autopay" by UPI Autopay packs (null: as now).
  Future<({int id, String? payUrl, double? amount})> createSubscription(String token, {required String sku, required int qty, required SubPlan plan, required Customer to, List<DateTime> skipDays = const [], PackPeriod? period, String? payBy, int? addressId, String? notes}) async {
    final j = await _send(() => _http.post(_u('/subscriptions'),
        headers: _bearer(token),
        body: jsonEncode({
          'sku': sku,
          'qty': qty,
          'frequency': plan.frequency.api,
          'weekdays': plan.weekdays,
          'everyN': plan.everyN,
          'startDate': ymd(plan.start),
          'endDate': plan.end == null ? null : ymd(plan.end!),
          'name': to.name,
          'phone': to.phone,
          'address': to.address,
          'pincode': to.pincode.isEmpty ? null : to.pincode,
          'lat': to.lat,
          'lng': to.lng,
          if (addressId != null) 'addressId': addressId,
          if (notes != null) 'notes': notes.trim(),
          'skipDays': [for (final d in skipDays) ymd(d)],
          if (period != null) 'period': period.toJson(),
          if (payBy != null) 'payBy': payBy,
        })));
    final pack = j['pack'];
    return (id: (j['id'] as num).toInt(), payUrl: j['url'] as String?, amount: pack is Map ? (pack['amount'] as num?)?.toDouble() : null);
  }

  /// The customer's UPI Autopay (subscriptions are paid by it): state, limit, recent charges.
  Future<Autopay> autopay(String token) async => Autopay.fromJson(await _send(() => _http.get(_u('/autopay'), headers: _bearer(token))));

  /// How long each subscription payment covers, from the next one on. Returns the autopay state.
  Future<Autopay> setPackPeriod(String token, PackPeriod p) async =>
      Autopay.fromJson(await _send(() => _http.put(_u('/autopay/period'), headers: _bearer(token), body: jsonEncode(p.toJson()))));

  /// "Try again" after a subscription pack could not be collected: raises the next one. Returns the autopay state.
  Future<Autopay> retryAutopay(String token) async => Autopay.fromJson(await _send(() => _http.post(_u('/autopay/retry'), headers: _bearer(token))));

  /// Pay for the subscription: returns Easebuzz's page, which opens the UPI app to approve autopay and pay the first
  /// period in one step, for one subscription ([subscriptionId]) or the one that needs it first.
  Future<String> payAutopay(String token, {int? subscriptionId}) async {
    final j = await _send(() => _http.post(_u('/autopay'), headers: _bearer(token), body: jsonEncode({if (subscriptionId != null) 'subscriptionId': subscriptionId})));
    return j['url'] as String;
  }

  /// [changes]: qty, frequency/weekdays/everyN, endDate, status (active | paused | cancelled).
  /// Cancelling answers what it did: [refunded] rupees back in the Gaia wallet, [autopayStopped] at the bank too.
  Future<({double refunded, bool autopayStopped})> updateSubscription(String token, int id, Map<String, Object?> changes) async {
    final j = await _send(() => _http.patch(_u('/subscriptions/$id'), headers: _bearer(token), body: jsonEncode(changes)));
    return (refunded: (j['refunded'] as num?)?.toDouble() ?? 0, autopayStopped: j['autopayStopped'] == true);
  }

  /// One day of one subscription: qty 0 skips it, null goes back to the plan.
  Future<void> setSubscriptionDay(String token, int id, DateTime day, int? qty) async {
    await _send(() => _http.put(_u('/subscriptions/$id/day'), headers: _bearer(token), body: jsonEncode({'day': ymd(day), 'qty': qty})));
  }

  /// Skip (or bring back) every subscription on one day.
  Future<void> setWholeDay(String token, DateTime day, bool skip) async {
    await _send(() => _http.put(_u('/subscriptions/day'), headers: _bearer(token), body: jsonEncode({'day': ymd(day), 'skip': skip})));
  }

  Future<int> setVacation(String token, DateTime from, DateTime to, {bool skip = true}) async {
    final j = await _send(() => _http.put(_u('/subscriptions/vacation'), headers: _bearer(token), body: jsonEncode({'from': ymd(from), 'to': ymd(to), 'skip': skip})));
    return (j['days'] as num?)?.toInt() ?? 0;
  }

  // ---- maps (the backend talks to Ola Maps; the key never reaches the phone) ----

  Future<MapConfig> mapConfig() async {
    final j = await _send(() => _http.get(_u('/geo/config')));
    return MapConfig(enabled: j['enabled'] == true, styleUrl: j['styleUrl'] as String?, stylePath: j['stylePath'] as String?);
  }

  /// Full URL of something on the backend, e.g. the map style.
  String absolute(String path) => '$_base$path';

  /// Ola's style made drawable on the phone, for backends that don't serve /geo/style yet:
  /// the key from [styleUrl] is put on every tile, font and icon URL (Ola refuses them without it).
  Future<String?> keyedOlaStyle(String styleUrl) async {
    final key = Uri.parse(styleUrl).queryParameters['api_key'];
    if (key == null || key.isEmpty) return null;
    String withKey(String u) => '$u${u.contains('?') ? '&' : '?'}api_key=$key';
    Future<Map<String, dynamic>?> get(String u) async {
      try {
        final r = await _http.get(Uri.parse(u.contains('api_key=') ? u : withKey(u))).timeout(_timeout);
        if (r.statusCode != 200) return null;
        final d = jsonDecode(utf8.decode(r.bodyBytes));
        return d is Map<String, dynamic> ? d : null;
      } catch (_) {
        return null;
      }
    }

    final style = await get(styleUrl);
    if (style == null) return null;
    final sources = (style['sources'] as Map?)?.cast<String, dynamic>() ?? {};
    await Future.wait(sources.entries.toList().map((e) async {
      final src = (e.value as Map).cast<String, dynamic>();
      final url = src['url'];
      if (url is! String) return;
      final tj = await get(url);
      final tiles = tj?['tiles'];
      if (tj == null || tiles is! List) return;
      sources[e.key] = {
        for (final kv in src.entries) if (kv.key != 'url') kv.key: kv.value,
        'tiles': [for (final t in tiles) withKey('$t')],
        if (tj['minzoom'] != null) 'minzoom': tj['minzoom'],
        if (tj['maxzoom'] != null) 'maxzoom': tj['maxzoom'],
        if (tj['attribution'] != null) 'attribution': tj['attribution'],
      };
    }));
    style['sources'] = sources;
    if (style['sprite'] is String) style['sprite'] = withKey(style['sprite'] as String);
    if (style['glyphs'] is String) style['glyphs'] = withKey(style['glyphs'] as String);
    return jsonEncode(style);
  }

  Future<List<PlaceSuggestion>> searchPlaces(String q, {GeoPoint? near}) async {
    final qs = {'q': q, if (near != null) 'lat': '${near.lat}', if (near != null) 'lng': '${near.lng}'};
    final j = await _send(() => _http.get(_u('/geo/autocomplete').replace(queryParameters: qs)));
    return ((j['suggestions'] as List?) ?? []).map((e) => PlaceSuggestion.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<PickedLocation?> reverse(double lat, double lng) async {
    final j = await _send(() => _http.get(_u('/geo/reverse').replace(queryParameters: {'lat': '$lat', 'lng': '$lng'})));
    final a = j['address'] as String?;
    return a == null ? null : PickedLocation(lat: lat, lng: lng, address: a, pincode: j['pincode'] as String?);
  }

  Future<RoutePath> route(GeoPoint from, GeoPoint to) async {
    final j = await _send(() => _http.get(_u('/geo/route').replace(queryParameters: {'from': '${from.lat},${from.lng}', 'to': '${to.lat},${to.lng}'})));
    return RoutePath.fromJson(j);
  }

  /// The Gaia wallet: { balance, entries: [{ amount, balanceAfter, kind, label, orderNo, complaintNo, note, at }] }.
  /// [check]: first settle money added lately that was never confirmed (the app was closed while paying).
  Future<Map<String, dynamic>> wallet(String token, {bool check = false}) => _send(() => _http.get(_u(check ? '/wallet?check=1' : '/wallet'), headers: _bearer(token)));

  /// Add [amount] rupees to the wallet: the key to open the Easebuzz checkout (UPI) with.
  Future<({String txnid, String accessKey, String mode})> startTopup(String token, int amount) async {
    final j = await _send(() => _http.post(_u('/wallet/topup'), headers: _bearer(token), body: jsonEncode({'amount': amount})));
    return (txnid: j['txnid'] as String, accessKey: j['accessKey'] as String, mode: (j['mode'] as String?) ?? 'production');
  }

  /// Whether the money came in (the server asks Easebuzz; the phone is never trusted), and the wallet now.
  Future<({bool added, Map<String, dynamic> wallet})> checkTopup(String token, String txnid) async {
    final j = await _send(() => _http.post(_u('/wallet/topup/$txnid'), headers: _bearer(token)));
    return (added: j['added'] == true, wallet: (j['wallet'] as Map).cast<String, dynamic>());
  }

  // ---- refer & earn ----

  Future<Referral> referral(String token) async => Referral.fromJson(await _send(() => _http.get(_u('/referral'), headers: _bearer(token))));

  /// The first name of the friend whose code this is. Throws [ApiException] when it is not a valid one.
  Future<String> referrer(String code) async =>
      '${(await _send(() => _http.get(_u('/referral').replace(queryParameters: {'code': code}))))['name']}';

  /// The customer's complaints and the problem types they can pick.
  Future<Map<String, dynamic>> complaints(String token) => _send(() => _http.get(_u('/complaints'), headers: _bearer(token)));

  /// Reports a problem with one of their orders; photos are base64 JPEGs.
  Future<Map<String, dynamic>> raiseComplaint(String token, Map<String, Object?> body) => _send(() => _http
      .post(_u('/complaints'), headers: _bearer(token), body: jsonEncode(body)));

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() call) async {
    final http.Response r;
    try {
      r = await call().timeout(_timeout);
    } on TimeoutException {
      throw ApiException('The server is taking too long. Please try again.');
    } catch (_) {
      throw ApiException('Could not reach the server. Check your internet connection.');
    }

    Map<String, dynamic> body = {};
    try {
      final decoded = jsonDecode(utf8.decode(r.bodyBytes));
      if (decoded is Map<String, dynamic>) body = decoded;
    } catch (_) {
      // not JSON - handled below
    }

    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    if (r.statusCode == 304) return body; // only asked for with If-None-Match: the caller keeps what it has

    final fields = <String, String>{};
    final raw = body['fields'];
    if (raw is Map) raw.forEach((k, v) => fields['$k'] = '$v');
    final msg = body['error'] is String
        ? body['error'] as String
        : r.statusCode == 429
            ? 'Too many requests. Please wait a minute.'
            : 'Something went wrong (${r.statusCode}). Please try again.';
    throw ApiException(msg, fields: fields, code: body['code'] is String ? body['code'] as String : null);
  }
}
