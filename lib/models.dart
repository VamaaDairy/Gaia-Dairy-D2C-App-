import 'dart:ui' show Color;

double _num(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

class Product {
  Product({
    required this.sku,
    required this.name,
    required this.category,
    required this.subCategory,
    required this.mrp,
    required this.price,
    this.size,
    this.description,
    this.image,
    this.images = const [],
    this.available = true,
  });

  /// false: hidden or switched off in Product Master - shown greyed as out of stock, can't be bought.
  final bool available;

  final String sku;
  final String name;
  final String category;
  final String subCategory;
  final String? size;
  final String? description;
  final String? image;

  /// Every photo of the product; falls back to just [image] on an older backend.
  final List<String> images;
  final double mrp;
  final double price;

  List<String> get gallery => images.isNotEmpty ? images : [if (image != null && image!.isNotEmpty) image!];
  int get offPercent => mrp > price ? ((mrp - price) / mrp * 100).round() : 0;

  factory Product.fromJson(Map<String, dynamic> j) {
    final name = j['name'] as String, category = (j['category'] as String?) ?? '';
    return Product(
      sku: j['sku'] as String,
      name: name,
      category: category,
      subCategory: (j['subCategory'] as String?) ?? '',
      size: j['size'] as String?,
      description: j['description'] as String?,
      image: j['image'] as String?,
      images: [for (final i in (j['images'] as List?) ?? const []) if (i is String && i.isNotEmpty) i],
      mrp: _num(j['mrp']),
      price: _num(j['price']),
      available: j['available'] != false,
    );
  }
}

class MenuCategory {
  MenuCategory({required this.name, required this.count, this.image});
  final String name;
  final int count;
  final String? image;

  factory MenuCategory.fromJson(Map<String, dynamic> j) => MenuCategory(
        name: j['name'] as String,
        count: (j['count'] as num).toInt(),
        image: j['image'] as String?,
      );
}

class DeliveryRule {
  const DeliveryRule({this.fee = 0, this.freeAbove = 0});
  final double fee;

  /// Free delivery from this subtotal up; 0 = never free.
  final double freeAbove;

  double forSubtotal(double subtotal) {
    if (subtotal <= 0) return 0;
    if (freeAbove > 0 && subtotal >= freeAbove) return 0;
    return fee;
  }
}

class Catalog {
  Catalog({required this.rule, required this.categories, required this.products, this.payOnline = false, this.referral});
  final DeliveryRule rule;

  /// Refer & Earn as the office set it; null while it is off.
  final ReferralOffer? referral;

  /// The server can take online payments (Easebuzz); otherwise only cash on delivery.
  final bool payOnline;
  final List<MenuCategory> categories;
  final List<Product> products;

  factory Catalog.fromJson(Map<String, dynamic> j) {
    final shop = (j['shop'] as Map<String, dynamic>?) ?? {};
    return Catalog(
      rule: DeliveryRule(fee: _num(shop['deliveryFee']), freeAbove: _num(shop['freeDeliveryAbove'])),
      categories: ((j['categories'] as List?) ?? []).map((e) => MenuCategory.fromJson(e as Map<String, dynamic>)).toList(),
      products: ((j['products'] as List?) ?? []).map((e) => Product.fromJson(e as Map<String, dynamic>)).toList(),
      payOnline: ((shop['paymentMethods'] as List?) ?? const []).contains('online'),
      referral: shop['referral'] is Map<String, dynamic> ? ReferralOffer.fromJson(shop['referral'] as Map<String, dynamic>) : null,
    );
  }
}

class CartLine {
  CartLine({required this.sku, required this.name, required this.price, required this.qty, this.image, this.size});
  final String sku;
  final String name;
  final double price;
  final String? image;
  final String? size;
  final int qty;

  double get total => price * qty;

  CartLine withQty(int q) => CartLine(sku: sku, name: name, price: price, image: image, size: size, qty: q);

  Map<String, dynamic> toJson() => {'sku': sku, 'name': name, 'price': price, 'image': image, 'size': size, 'qty': qty};

  factory CartLine.fromJson(Map<String, dynamic> j) => CartLine(
        sku: j['sku'] as String,
        name: j['name'] as String,
        price: _num(j['price']),
        image: j['image'] as String?,
        size: j['size'] as String?,
        qty: (j['qty'] as num).toInt(),
      );
}

class OrderItem {
  OrderItem({required this.sku, required this.name, required this.qty, required this.unitPrice, required this.lineTotal, this.image, this.discount = 0, this.free = false});
  final String sku;
  final String name;
  final String? image;
  final int qty;
  final double unitPrice;
  final double lineTotal;

  /// Taken off this line by an offer (the order's [Order.discount] includes it).
  final double discount;

  /// Given free by an offer (price 0).
  final bool free;

  factory OrderItem.fromJson(Map<String, dynamic> j) => OrderItem(
        sku: j['sku'] as String,
        name: j['name'] as String,
        image: j['image'] as String?,
        qty: (j['qty'] as num).toInt(),
        unitPrice: _num(j['unitPrice']),
        lineTotal: _num(j['lineTotal']),
        discount: _num(j['discount']),
        free: j['free'] == true,
      );
}

class Order {
  Order({
    required this.orderNo,
    required this.accessKey,
    required this.status,
    required this.statusLabel,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.createdAt,
    this.deliveredAt,
    this.billDay,
    this.riderRating,
    this.riderRatingNote,
    this.tip,
    this.tipAmounts = const [],
    required this.name,
    required this.phone,
    required this.address,
    required this.subtotal,
    required this.deliveryFee,
    required this.total,
    required this.items,
    this.discount = 0,
    this.couponCode,
    this.offers = const [],
    this.pincode,
    this.notes,
    this.id,
    this.lat,
    this.lng,
    this.deliveryOtp,
    this.rider,
  });

  /// Only riders get the id (to act on the order).
  final int? id;
  final double? lat;
  final double? lng;
  /// The code the customer reads out at the door (never sent to riders).
  final String? deliveryOtp;
  final RiderInfo? rider;

  bool get hasPin => lat != null && lng != null;
  bool get isOpen => status == 'placed' || status == 'confirmed' || status == 'out_for_delivery';

  final String orderNo;
  final String accessKey;
  final String status;
  final String statusLabel;
  final String paymentMethod;
  final String paymentStatus;
  final DateTime createdAt;

  /// When it was handed over (delivered orders only).
  final DateTime? deliveredAt;

  /// The day this order counts for on an invoice (only sent when orders are asked for by date).
  final DateTime? billDay;

  /// The stars (1-5) and note the customer gave the delivery partner, once they have.
  final int? riderRating;
  final String? riderRatingNote;

  /// The tip given to the delivery partner; apart from [total]. [tipAmounts] is what to offer while one can be given,
  /// empty when not (no delivery partner yet, given already, or long delivered).
  final double? tip;
  final List<int> tipAmounts;
  final String name;
  final String phone;
  final String address;
  final String? pincode;
  final String? notes;
  final double subtotal;
  final double deliveryFee;
  final double total;
  final List<OrderItem> items;

  /// Taken off by offers (included in [total]); [couponCode] if one was used, and the offers' names.
  final double discount;
  final String? couponCode;
  final List<String> offers;

  int get itemCount => items.fold(0, (s, i) => s + i.qty);

  factory Order.fromJson(Map<String, dynamic> j) => Order(
        orderNo: j['orderNo'] as String,
        accessKey: j['accessKey'] as String,
        status: j['status'] as String,
        statusLabel: (j['statusLabel'] as String?) ?? (j['status'] as String),
        paymentMethod: (j['paymentMethod'] as String?) ?? 'cod',
        paymentStatus: (j['paymentStatus'] as String?) ?? 'pending',
        createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
        deliveredAt: j['deliveredAt'] == null ? null : DateTime.parse(j['deliveredAt'] as String).toLocal(),
        billDay: j['billDay'] is String ? DateTime.tryParse(j['billDay'] as String) : null,
        riderRating: (j['riderRating'] as num?)?.toInt(),
        riderRatingNote: j['riderRatingNote'] as String?,
        tip: (j['tip'] as num?)?.toDouble(),
        tipAmounts: [for (final a in (j['tipAmounts'] as List?) ?? const []) (a as num).toInt()],
        name: j['name'] as String,
        phone: j['phone'] as String,
        address: j['address'] as String,
        pincode: j['pincode'] as String?,
        notes: j['notes'] as String?,
        subtotal: _num(j['subtotal']),
        deliveryFee: _num(j['deliveryFee']),
        total: _num(j['total']),
        items: ((j['items'] as List?) ?? []).map((e) => OrderItem.fromJson(e as Map<String, dynamic>)).toList(),
        discount: _num(j['discount']),
        couponCode: j['couponCode'] as String?,
        offers: [for (final o in (j['offers'] as List?) ?? const []) if (o is Map && o['title'] is String) o['title'] as String],
        id: (j['id'] as num?)?.toInt(),
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        deliveryOtp: j['deliveryOtp'] as String?,
        rider: j['rider'] is Map<String, dynamic> ? RiderInfo.fromJson(j['rider'] as Map<String, dynamic>) : null,
      );
}

/// What the customer types at checkout; also remembered for next time.
class Customer {
  const Customer({this.name = '', this.phone = '', this.address = '', this.pincode = '', this.lat, this.lng, this.firstName = '', this.lastName = '', this.dob, this.anniversary});
  final double? lat;
  final double? lng;
  final String name;
  final String phone;
  final String address;
  final String pincode;
  final String firstName;
  final String lastName;
  final DateTime? dob;
  final DateTime? anniversary;

  Customer _with({required String address, required String pincode, double? lat, double? lng}) => Customer(
      name: name, phone: phone, address: address, pincode: pincode, lat: lat, lng: lng,
      firstName: firstName, lastName: lastName, dob: dob, anniversary: anniversary);

  /// The same person, delivered to [a].
  Customer at(SavedAddress a) => _with(address: a.address, pincode: a.pincode, lat: a.lat, lng: a.lng);

  /// The same person at [o]'s address.
  Customer atAddressOf(Customer o) => _with(address: o.address, pincode: o.pincode, lat: o.lat, lng: o.lng);

  Map<String, dynamic> toJson() => {
        'name': name, 'phone': phone, 'address': address, 'pincode': pincode, 'lat': lat, 'lng': lng,
        'firstName': firstName, 'lastName': lastName,
        'dob': dob == null ? null : ymd(dob!), 'anniversary': anniversary == null ? null : ymd(anniversary!),
      };

  static DateTime? _day(Object? v) => v is String ? DateTime.tryParse(v.length > 10 ? v.substring(0, 10) : v) : null;

  factory Customer.fromJson(Map<String, dynamic> j) => Customer(
        name: (j['name'] as String?) ?? '',
        phone: (j['phone'] as String?) ?? '',
        address: (j['address'] as String?) ?? '',
        pincode: (j['pincode'] as String?) ?? '',
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        firstName: (j['firstName'] as String?) ?? '',
        lastName: (j['lastName'] as String?) ?? '',
        dob: _day(j['dob']),
        anniversary: _day(j['anniversary']),
      );
}

/// One of the customer's saved delivery addresses; the main one is used unless another is chosen.
class SavedAddress {
  const SavedAddress({required this.id, this.label = 'Home', this.houseNo = '', this.street = '', this.landmark = '', required this.address, this.pincode = '', this.lat, this.lng, this.isMain = false});
  final int id;
  final String label;
  final String houseNo;
  final String street;
  final String landmark;

  /// the whole address as it is printed on an order
  final String address;
  final String pincode;
  final double? lat;
  final double? lng;
  final bool isMain;

  /// Has the house, street, pincode and pin the delivery needs (an address from before may miss some).
  bool get complete => houseNo.isNotEmpty && street.isNotEmpty && pincode.isNotEmpty && lat != null && lng != null;

  factory SavedAddress.fromJson(Map<String, dynamic> j) => SavedAddress(
        id: (j['id'] as num).toInt(),
        label: (j['label'] as String?) ?? 'Home',
        houseNo: (j['houseNo'] as String?) ?? '',
        street: (j['street'] as String?) ?? '',
        landmark: (j['landmark'] as String?) ?? '',
        address: (j['address'] as String?) ?? '',
        pincode: (j['pincode'] as String?) ?? '',
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        isMain: j['isDefault'] == true,
      );
}

/// The rider on a customer's order. Position is only filled once the order is out for delivery.
class RiderInfo {
  const RiderInfo({required this.name, required this.phone, this.lat, this.lng, this.locationAt});
  final String name;
  final String phone;
  final double? lat;
  final double? lng;
  final DateTime? locationAt;

  bool get hasPosition => lat != null && lng != null;

  factory RiderInfo.fromJson(Map<String, dynamic> j) => RiderInfo(
        name: (j['name'] as String?) ?? 'Delivery partner',
        phone: (j['phone'] as String?) ?? '',
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        locationAt: j['locationAt'] is String ? DateTime.tryParse(j['locationAt'] as String)?.toLocal() : null,
      );
}

/// A point on the map.
class GeoPoint {
  const GeoPoint(this.lat, this.lng);
  final double lat;
  final double lng;
}

/// A place the customer picked (search result, map pin or current location).
class PickedLocation {
  const PickedLocation({required this.lat, required this.lng, required this.address, this.pincode});
  final double lat;
  final double lng;
  final String address;
  final String? pincode;
}

class PlaceSuggestion {
  const PlaceSuggestion({required this.title, required this.address, required this.lat, required this.lng});
  final String title;
  final String address;
  final double lat;
  final double lng;

  factory PlaceSuggestion.fromJson(Map<String, dynamic> j) => PlaceSuggestion(
        title: (j['title'] as String?) ?? '',
        address: (j['address'] as String?) ?? '',
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
      );
}

/// Driving route between two points: the line to draw plus distance and time.
class RouteStep {
  const RouteStep(this.text, this.distanceM, this.maneuver);
  final String text;
  final double distanceM;
  final String maneuver;

  String get distance => distanceM < 1000 ? '${distanceM.round()} m' : '${(distanceM / 1000).toStringAsFixed(1)} km';
}

class RoutePath {
  const RoutePath({required this.points, this.distanceM, this.durationS, this.steps = const []});
  final List<RouteStep> steps;
  final List<GeoPoint> points;
  final double? distanceM;
  final double? durationS;

  String get eta {
    final s = durationS;
    if (s == null || s <= 0) return '';
    final m = (s / 60).ceil();
    return m < 60 ? '$m min' : '${m ~/ 60} h ${m % 60} min';
  }

  String get distance {
    final d = distanceM;
    if (d == null || d <= 0) return '';
    return d < 1000 ? '${d.round()} m' : '${(d / 1000).toStringAsFixed(1)} km';
  }

  factory RoutePath.fromJson(Map<String, dynamic> j) => RoutePath(
        points: ((j['points'] as List?) ?? []).map((p) => GeoPoint((p[0] as num).toDouble(), (p[1] as num).toDouble())).toList(),
        distanceM: (j['distanceM'] as num?)?.toDouble(),
        durationS: (j['durationS'] as num?)?.toDouble(),
        steps: ((j['steps'] as List?) ?? [])
            .map((t) => RouteStep(t['text'] as String, (t['distanceM'] as num).toDouble(), (t['maneuver'] as String?) ?? ''))
            .toList(),
      );
}

class MapConfig {
  const MapConfig({required this.enabled, this.styleUrl, this.stylePath});
  final bool enabled;

  /// Ola's own style URL (its tiles come back 401 unless the key is added to each request).
  final String? styleUrl;

  /// The ready-to-draw style on our backend, with the key on every tile URL. Newer backends only.
  final String? stylePath;
}

/// One slide of the home-screen carousel: an uploaded poster, or a designed card
/// (title, subtitle, colour) that can point at a product.
class ShopBanner {
  const ShopBanner({required this.id, required this.title, required this.bgColor, this.subtitle, this.cta, this.sku, this.image, this.category, this.offerId, this.offerBadge});

  final int id;
  final String title;
  final String? subtitle;
  final String? cta;

  /// Tapping opens this product; on a designed card its photo and price show too.
  final String? sku;

  /// Tapping opens this category instead.
  final String? category;

  /// Tapping opens this offer (only while it runs); [offerBadge] shows on the card.
  final int? offerId;
  final String? offerBadge;
  final Color bgColor;

  /// Full URL of an uploaded poster. When set it fills the whole slide.
  final String? image;

  factory ShopBanner.fromJson(Map<String, dynamic> j, {required String base}) {
    final img = j['image'] as String?;
    return ShopBanner(
      id: (j['id'] as num).toInt(),
      title: (j['title'] as String?) ?? '',
      subtitle: j['subtitle'] as String?,
      cta: j['cta'] as String?,
      sku: j['sku'] as String?,
      category: j['category'] as String?,
      offerId: (j['offerId'] as num?)?.toInt(),
      offerBadge: j['offerBadge'] as String?,
      bgColor: _hex(j['bgColor'] as String?),
      image: img == null ? null : (img.startsWith('http') ? img : '$base$img'),
    );
  }

  static Color _hex(String? s) {
    final v = int.tryParse((s ?? '').replaceFirst('#', ''), radix: 16);
    return v == null ? const Color(0xFF2F3992) : Color(0xFF000000 | v);
  }
}

/// Shown until the server has banners to give (e.g. an older backend without /banners).
/// Keep in step with the seed in db/049_shop_banner.sql.
const defaultBanners = [
  ShopBanner(id: -1, title: 'Farm-fresh goodness at your doorstep', subtitle: 'Antibiotic free. Untouched by hand.', bgColor: Color(0xFF2F3992)),
  ShopBanner(id: -2, title: 'Quality products curated for your healthy routine', subtitle: 'Gaia Toned Milk, packed fresh every morning', cta: 'Order milk', sku: '1003', bgColor: Color(0xFF2F3992)),
  ShopBanner(id: -3, title: 'Pure Desi Ghee, slow-cooked the traditional way', cta: 'Shop ghee', sku: '1031', bgColor: Color(0xFF2F3992)),
  ShopBanner(id: -4, title: 'Soft, fresh paneer, rich in protein', cta: 'Add paneer', sku: '1005', bgColor: Color(0xFF2F3992)),
  ShopBanner(id: -5, title: 'Pin your exact doorstep for perfectly timed delivery', subtitle: 'Drop a pin on the map at checkout', bgColor: Color(0xFF2F3992)),
];

// ---- subscriptions ----

String ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime parseYmd(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// How often a subscription comes. Names match the backend.
enum Frequency {
  daily('daily', 'Daily'),
  alternate('alternate', 'Alternate'),
  weekdays('weekdays', 'Custom'),
  everyN('every_n', 'Every nth day'),
  skipN('skip_n', "Don't deliver on nth day");

  const Frequency(this.api, this.label);
  final String api;
  final String label;
  static Frequency of(String s) => Frequency.values.firstWhere((f) => f.api == s, orElse: () => Frequency.daily);
}

const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// A plan: what normally comes and when. Also used on the phone to preview a plan before saving.
class SubPlan {
  const SubPlan({required this.frequency, required this.start, this.weekdays = const [], this.everyN = 3, this.end});
  final Frequency frequency;
  final DateTime start;
  final DateTime? end;

  /// ISO weekdays, 1 = Monday ... 7 = Sunday (for [Frequency.weekdays]).
  final List<int> weekdays;
  final int everyN;

  /// Same rule as the backend: is a delivery due on [day]?
  bool due(DateTime day) {
    final d = DateTime(day.year, day.month, day.day), s = DateTime(start.year, start.month, start.day);
    if (d.isBefore(s) || (end != null && d.isAfter(end!))) return false;
    final since = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(s.year, s.month, s.day)).inDays;
    return switch (frequency) {
      Frequency.daily => true,
      Frequency.alternate => since % 2 == 0,
      Frequency.weekdays => weekdays.contains(d.weekday),
      Frequency.everyN => since % everyN == 0,
      Frequency.skipN => (since + 1) % everyN != 0,
    };
  }

  String get describe => switch (frequency) {
        Frequency.daily => 'Every day',
        Frequency.alternate => 'Alternate days',
        Frequency.weekdays => weekdays.map((w) => weekdayShort[w - 1]).join(', '),
        Frequency.everyN => 'Every $everyN days',
        Frequency.skipN => 'Daily, not every ${everyN}th day',
      };
}

class Subscription {
  const Subscription({required this.id, required this.sku, required this.name, required this.qty, required this.plan, required this.status, this.image, this.price, this.size, this.outOfStock = false, this.renews = true, this.byWallet = false, this.address, this.each, this.pack, this.money, this.renewal, this.paidDays});
  final int id;
  final String sku;
  final String name;
  final String? image;
  final double? price;
  final String? size;
  final int qty;
  final SubPlan plan;

  /// active, paused
  final String status;
  bool get paused => status == 'paused';

  /// The product is out of stock: no deliveries until it is back, then they start again by themselves.
  final bool outOfStock;

  /// false: stopped before stopping returned the money - its paid deliveries still come, then it ends (no renewal)
  final bool renews;

  /// Paid from the Gaia wallet (it ends when that is used) or by UPI Autopay (it renews). Never changes once started.
  final bool byWallet;

  /// where this one is delivered
  final String? address;

  /// what one usual delivery costs
  final double? each;

  /// its own payments
  final SubPack? pack;

  /// what was paid, what is used, and each coming delivery (null: nothing paid yet)
  final SubMoney? money;

  /// the next autopay payment (null: it does not renew)
  final SubRenewal? renewal;

  /// the coming days its money pays for (null: the server did not say)
  final Set<DateTime>? paidDays;

  /// Something is paid for it.
  bool get started => money != null || (pack?.daysLeft ?? 0) > 0;

  /// Deliveries still to come that are paid for.
  int get left => money?.coming.length ?? pack?.daysLeft ?? 0;

  /// The day of the last of them.
  DateTime? get till => money != null ? (money!.coming.isEmpty ? null : money!.coming.last.day) : pack?.paidTill;

  /// Nothing comes after the paid deliveries: from the wallet, or stopped.
  bool get endsWhenUsed => started && (byWallet || !renews);

  factory Subscription.fromJson(Map<String, dynamic> j) => Subscription(
        id: (j['id'] as num).toInt(),
        sku: j['sku'] as String,
        name: j['name'] as String,
        image: j['image'] as String?,
        price: (j['price'] as num?)?.toDouble(),
        size: j['size'] as String?,
        qty: (j['qty'] as num).toInt(),
        status: j['status'] as String,
        outOfStock: j['outOfStock'] == true,
        renews: j['renews'] != false,
        byWallet: j['payBy'] == 'wallet',
        address: j['address'] as String?,
        each: (j['each'] as num?)?.toDouble(),
        pack: j['pack'] is Map<String, dynamic> ? SubPack.fromJson(j['pack'] as Map<String, dynamic>) : null,
        money: j['money'] is Map<String, dynamic> ? SubMoney.fromJson(j['money'] as Map<String, dynamic>) : null,
        renewal: j['renewal'] is Map<String, dynamic> ? SubRenewal.fromJson(j['renewal'] as Map<String, dynamic>) : null,
        paidDays: j['paidDays'] is List ? {for (final d in j['paidDays'] as List) parseYmd(d as String)} : null,
        plan: SubPlan(
          frequency: Frequency.of(j['frequency'] as String),
          start: parseYmd(j['startDate'] as String),
          end: j['endDate'] == null ? null : parseYmd(j['endDate'] as String),
          weekdays: [for (final w in (j['weekdays'] as List?) ?? const []) (w as num).toInt()],
          everyN: (j['everyN'] as num?)?.toInt() ?? 3,
        ),
      );
}

/// A subscription's money: paid - used = left, and the coming deliveries it pays for with what is left after each.
class SubMoney {
  const SubMoney({required this.paid, required this.used, required this.usedDays, required this.left, required this.coming});
  final double paid;
  final double used;
  final int usedDays;
  final double left;
  final List<ComingDelivery> coming;

  factory SubMoney.fromJson(Map<String, dynamic> j) => SubMoney(
        paid: (j['paid'] as num?)?.toDouble() ?? 0,
        used: (j['used'] as num?)?.toDouble() ?? 0,
        usedDays: (j['usedDays'] as num?)?.toInt() ?? 0,
        left: (j['left'] as num?)?.toDouble() ?? 0,
        coming: [for (final e in (j['coming'] as List?) ?? const []) ComingDelivery.fromJson(e as Map<String, dynamic>)],
      );
}

class ComingDelivery {
  const ComingDelivery({required this.day, required this.qty, required this.amount, required this.left, this.ordered = false});
  final DateTime day;
  final int qty;
  final double amount;

  /// what is left of the money after it
  final double left;

  /// its order is made: it can no longer be changed
  final bool ordered;

  factory ComingDelivery.fromJson(Map<String, dynamic> j) => ComingDelivery(
        day: parseYmd(j['day'] as String),
        qty: (j['qty'] as num).toInt(),
        amount: (j['amount'] as num).toDouble(),
        left: (j['left'] as num?)?.toDouble() ?? 0,
        ordered: j['ordered'] == true,
      );
}

/// The next autopay payment: how much, for how many deliveries, and about when (null: it is on its way now).
class SubRenewal {
  const SubRenewal({required this.amount, required this.days, this.on});
  final double amount;
  final int days;
  final DateTime? on;

  factory SubRenewal.fromJson(Map<String, dynamic> j) => SubRenewal(
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        days: (j['days'] as num?)?.toInt() ?? 0,
        on: j['on'] is String ? parseYmd(j['on'] as String) : null,
      );
}

class SubItem {
  const SubItem({required this.subscriptionId, required this.sku, required this.name, required this.qty, required this.planQty, required this.changed, this.image});
  final int subscriptionId;
  final String sku;
  final String name;
  final String? image;
  final int qty;
  final int planQty;
  final bool changed;

  factory SubItem.fromJson(Map<String, dynamic> j) => SubItem(
        subscriptionId: (j['subscriptionId'] as num).toInt(),
        sku: j['sku'] as String,
        name: j['name'] as String,
        image: j['image'] as String?,
        qty: (j['qty'] as num).toInt(),
        planQty: (j['planQty'] as num).toInt(),
        changed: j['changed'] == true,
      );
}

/// What a calendar day looks like, as in the legend: vacation (skipped), delivered, upcoming, no delivery.
enum DayKind { vacation, delivered, upcoming, none }

class SubDay {
  const SubDay({required this.day, required this.items, required this.state, required this.editable, this.orderNo, this.orderStatus, this.accessKey});
  final DateTime day;
  final List<SubItem> items;

  /// planned, changed, skipped, ordered, none
  final String state;
  final bool editable;
  final String? orderNo;
  final String? orderStatus;
  final String? accessKey;

  int get count => items.fold(0, (n, i) => n + i.qty);
  DayKind get kind {
    if (state == 'skipped') return DayKind.vacation;
    if (state == 'ordered' && orderStatus == 'delivered') return DayKind.delivered;
    if (state == 'none' || (state == 'ordered' && orderStatus == 'cancelled')) return DayKind.none;
    return DayKind.upcoming;
  }

  factory SubDay.fromJson(Map<String, dynamic> j) => SubDay(
        day: parseYmd(j['day'] as String),
        items: [for (final e in (j['items'] as List?) ?? const []) SubItem.fromJson(e as Map<String, dynamic>)],
        state: j['state'] as String,
        editable: j['editable'] == true,
        orderNo: j['orderNo'] as String?,
        orderStatus: j['orderStatus'] as String?,
        accessKey: j['accessKey'] as String?,
      );
}

class SubCalendar {
  const SubCalendar({required this.firstEditable, required this.cutoffHour, required this.subscriptions, required this.days, this.pack, this.vacationDays = const [], this.deliverTo, this.deliverNotes = ''});
  final DateTime firstEditable;

  /// Paying by autopay, 30 deliveries at a time: what is left of the paid ones (null when paying cash).
  final SubPack? pack;
  final int cutoffHour;
  final List<Subscription> subscriptions;
  final List<SubDay> days;

  /// coming days the customer is away
  final List<DateTime> vacationDays;

  /// where the subscription deliveries go (null without one), and what the delivery partner is asked to do
  final String? deliverTo;
  final String deliverNotes;

  /// The vacations ahead, as first and last day.
  List<({DateTime from, DateTime to})> get vacations {
    final out = <({DateTime from, DateTime to})>[];
    for (final d in [...vacationDays]..sort()) {
      if (out.isNotEmpty && d == DateTime(out.last.to.year, out.last.to.month, out.last.to.day + 1)) {
        out[out.length - 1] = (from: out.last.from, to: d);
      } else {
        out.add((from: d, to: d));
      }
    }
    return out;
  }

  SubDay? on(DateTime d) {
    for (final x in days) {
      if (x.day.year == d.year && x.day.month == d.month && x.day.day == d.day) return x;
    }
    return null;
  }

  /// Only what will really come: a subscription that ends when its money is used has no deliveries after that.
  static List<SubDay> _real(List<SubDay> days, List<Subscription> subs) {
    final ending = {for (final s in subs) if (s.endsWhenUsed && s.paidDays != null && !s.outOfStock && !s.paused) s.id: s.paidDays!};
    if (ending.isEmpty) return days;
    final now = DateTime.now(), today = DateTime(now.year, now.month, now.day);
    return [
      for (final d in days)
        if (d.state == 'ordered' || d.state == 'none' || !d.day.isAfter(today) || d.items.every((i) => i.qty == 0 || (ending[i.subscriptionId]?.contains(d.day) ?? true)))
          d
        else
          () {
            final items = [for (final i in d.items) if (i.qty == 0 || (ending[i.subscriptionId]?.contains(d.day) ?? true)) i];
            return SubDay(day: d.day, items: items, state: items.any((i) => i.qty > 0) ? d.state : 'none', editable: d.editable);
          }(),
    ];
  }

  factory SubCalendar.fromJson(Map<String, dynamic> j) {
    final subs = [for (final e in (j['subscriptions'] as List?) ?? const []) Subscription.fromJson(e as Map<String, dynamic>)];
    return SubCalendar(
        firstEditable: parseYmd(j['firstEditableDay'] as String),
        cutoffHour: (j['cutoffHour'] as num?)?.toInt() ?? 21,
        subscriptions: subs,
        days: _real([for (final e in (j['days'] as List?) ?? const []) SubDay.fromJson(e as Map<String, dynamic>)], subs),
        pack: j['pack'] is Map<String, dynamic> ? SubPack.fromJson(j['pack'] as Map<String, dynamic>) : null,
        vacationDays: [for (final d in (j['vacationDays'] as List?) ?? const []) parseYmd(d as String)],
        deliverTo: (j['deliverTo'] as Map?)?['address'] as String?,
        deliverNotes: ((j['deliverTo'] as Map?)?['notes'] as String?) ?? '',
      );
  }
}

/// How long one subscription payment covers: weeks, months, or a number of days (up to a date the customer picked).
class PackPeriod {
  const PackPeriod(this.unit, this.len);
  static const fourWeeks = PackPeriod('weeks', 4);
  static const oneMonth = PackPeriod('month', 1);
  static const threeMonths = PackPeriod('month', 3);

  /// weeks, month, days
  final String unit;
  final int len;

  String get label => switch (unit) {
        'weeks' => len == 1 ? '1 week' : '$len weeks',
        'month' => len == 1 ? '1 month' : '$len months',
        _ => '$len days',
      };

  /// The first day after a period that starts on [start] (a month keeps its day; 31 Jan runs to the end of February).
  DateTime end(DateTime start) {
    switch (unit) {
      case 'weeks':
        return DateTime(start.year, start.month, start.day + 7 * len);
      case 'month':
        final last = DateTime(start.year, start.month + len + 1, 0).day;
        return start.day > last ? DateTime(start.year, start.month + len, last + 1) : DateTime(start.year, start.month + len, start.day);
      default:
        return DateTime(start.year, start.month, start.day + len);
    }
  }

  Map<String, Object> toJson() => {'unit': unit, 'len': len};
  @override
  bool operator ==(Object other) => other is PackPeriod && other.unit == unit && other.len == len;
  @override
  int get hashCode => Object.hash(unit, len);

  static PackPeriod? fromJson(Object? j) {
    if (j is! Map<String, dynamic>) return null;
    final u = j['unit'], l = j['len'];
    return u is String && l is num ? PackPeriod(u, l.toInt()) : null;
  }
}

/// Subscriptions on autopay are paid a period at a time ("a pack"): every delivery the plan makes in it. Skipped days use none, so a pack lasts until
/// its deliveries are done; the next one is debited a few days before they run out.
class SubPack {
  const SubPack({required this.daysLeft, this.balance, this.paidTill, this.open, this.unpaid = false, this.period});

  /// how long each payment covers
  final PackPeriod? period;

  /// paid deliveries still to come
  final int daysLeft;

  /// the money left of what was paid
  final double? balance;

  /// the day of the last paid delivery, as the plan stands
  final DateTime? paidTill;

  /// the next pack, on its way to the bank (null when none)
  final PackPayment? open;

  /// the last pack could not be collected: deliveries stop when the paid ones are used; the customer can try again
  final bool unpaid;

  factory SubPack.fromJson(Map<String, dynamic> j) => SubPack(
        daysLeft: (j['daysLeft'] as num?)?.toInt() ?? 0,
        balance: (j['balance'] as num?)?.toDouble(),
        paidTill: j['paidTill'] is String ? parseYmd(j['paidTill'] as String) : null,
        open: j['open'] is Map<String, dynamic> ? PackPayment.fromJson(j['open'] as Map<String, dynamic>) : null,
        unpaid: j['unpaid'] == true,
        period: PackPeriod.fromJson(j['period']),
      );
}

class PackPayment {
  const PackPayment({required this.status, required this.amount, required this.days});
  final String status;
  final double amount;
  final int days;

  factory PackPayment.fromJson(Map<String, dynamic> j) => PackPayment(
        status: j['status'] as String? ?? 'pending',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        days: (j['days'] as num?)?.toInt() ?? 30,
      );
}

/// A customer's subscription payments by UPI Autopay: set up and first paid while subscribing, then each period is
/// debited by itself.
class Autopay {
  const Autopay({this.state = 'none', this.required = false, this.available = false, this.maxAmount, this.upiHandle, this.validTill, this.charges = const [], this.pack, this.period = PackPeriod.oneMonth});

  /// none (not set up or stopped), pending (waiting for the UPI app), active
  final String state;

  /// Subscriptions can only start with autopay on.
  final bool required;

  /// Autopay can be set up right now.
  final bool available;
  final double? maxAmount;

  final String? upiHandle;
  final String? validTill;
  final List<AutopayCharge> charges;


  /// Subscription packs (a period at a time): null until the first one.
  final SubPack? pack;

  /// How long each subscription payment covers (the customer's choice).
  final PackPeriod period;

  bool get active => state == 'active';

  factory Autopay.fromJson(Map<String, dynamic> j) => Autopay(
        state: (j['state'] as String?) ?? 'none',
        required: j['required'] == true,
        available: j['available'] == true,
        maxAmount: (j['maxAmount'] as num?)?.toDouble(),
        upiHandle: j['upiHandle'] as String?,
        validTill: j['validTill'] as String?,
        charges: [for (final c in (j['charges'] as List?) ?? const []) AutopayCharge.fromJson(c as Map<String, dynamic>)],
        pack: j['pack'] is Map<String, dynamic> ? SubPack.fromJson(j['pack'] as Map<String, dynamic>) : null,
        period: PackPeriod.fromJson(j['period']) ?? PackPeriod.oneMonth,
      );
}

class AutopayCharge {
  const AutopayCharge({required this.orderNo, required this.amount, required this.status, this.day, this.failure, this.paidAt, this.kind = 'delivery', this.days});

  /// 'pack' (a subscription pack of [days] deliveries) or 'delivery' (one order)
  final String kind;
  final int? days;
  bool get pack => kind == 'pack';
  final String orderNo;
  final double amount;

  /// pending / notifying / notified / presenting: on its way; paid; unpaid: the customer pays it in the app
  final String status;
  final String? day;
  final String? failure;
  final DateTime? paidAt;

  factory AutopayCharge.fromJson(Map<String, dynamic> j) => AutopayCharge(
        kind: j['kind'] as String? ?? 'delivery',
        days: (j['days'] as num?)?.toInt(),
        orderNo: (j['orderNo'] as String?) ?? '',
        amount: (j['amount'] as num).toDouble(),
        status: j['status'] as String,
        day: j['day'] as String?,
        failure: j['failure'] as String?,
        paidAt: j['paidAt'] == null ? null : DateTime.tryParse(j['paidAt'] as String)?.toLocal(),
      );
}


/// An offer from the Dashboard (Marketing > Offers). The server applies it to orders; the app shows it.
class Offer {
  const Offer({
    required this.id,
    required this.title,
    required this.kind,
    required this.appliesTo,
    this.badge,
    this.description,
    this.skus = const [],
    this.categories = const [],
    this.percent,
    this.amount,
    this.maxDiscount,
    this.buyQty,
    this.freeSku,
    this.freeQty,
    this.minQty = 0,
    this.minAmount = 0,
    this.code,
    this.firstOrderOnly = false,
    this.endsAt,
  });

  final int id;
  final String title;
  final String? badge;
  final String? description;

  /// 'percent', 'flat' or 'free_item'
  final String kind;

  /// 'cart', 'products' or 'categories'
  final String appliesTo;
  final List<String> skus;
  final List<String> categories;
  final double? percent;
  final double? amount;
  final double? maxDiscount;
  final int? buyQty;
  final String? freeSku;
  final int? freeQty;
  final int minQty;
  final double minAmount;

  /// Applies only when the customer types it at checkout.
  final String? code;
  final bool firstOrderOnly;
  final DateTime? endsAt;

  bool get isFree => kind == 'free_item';

  /// Does it apply to this product (for the ribbon on its photo)?
  bool covers(Product p) {
    if (appliesTo == 'products') return skus.contains(p.sku);
    if (appliesTo == 'categories') return categories.any((c) => c.toLowerCase() == p.category.toLowerCase());
    return false;
  }

  /// The short ribbon text: the Dashboard's badge, else made from the offer.
  String get tag {
    if ((badge ?? '').trim().isNotEmpty) return badge!.trim();
    String n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    switch (kind) {
      case 'percent':
        return '${n(percent ?? 0)}% OFF';
      case 'flat':
        return '\u20B9${n(amount ?? 0)} OFF';
      default:
        return appliesTo == 'cart' ? 'FREE GIFT' : 'BUY ${buyQty ?? 1} GET ${freeQty ?? 1}';
    }
  }

  factory Offer.fromJson(Map<String, dynamic> j) => Offer(
        id: (j['id'] as num).toInt(),
        title: (j['title'] as String?) ?? '',
        badge: j['badge'] as String?,
        description: j['description'] as String?,
        kind: (j['kind'] as String?) ?? 'percent',
        appliesTo: (j['appliesTo'] as String?) ?? 'cart',
        skus: [for (final s in (j['skus'] as List?) ?? const []) s.toString()],
        categories: [for (final s in (j['categories'] as List?) ?? const []) s.toString()],
        percent: (j['percent'] as num?)?.toDouble(),
        amount: (j['amount'] as num?)?.toDouble(),
        maxDiscount: (j['maxDiscount'] as num?)?.toDouble(),
        buyQty: (j['buyQty'] as num?)?.toInt(),
        freeSku: j['freeSku'] as String?,
        freeQty: (j['freeQty'] as num?)?.toInt(),
        minQty: (j['minQty'] as num?)?.toInt() ?? 0,
        minAmount: _num(j['minAmount']),
        code: j['code'] as String?,
        firstOrderOnly: j['firstOrderOnly'] == true,
        endsAt: j['endsAt'] is String ? DateTime.tryParse(j['endsAt'] as String)?.toLocal() : null,
      );
}

/// A free item an offer adds to the cart.
class FreeItem {
  const FreeItem({required this.sku, required this.name, required this.qty, required this.worth, required this.offer, this.image});
  final String sku;
  final String name;
  final String? image;
  final int qty;

  /// its normal price each
  final double worth;
  final String offer;

  factory FreeItem.fromJson(Map<String, dynamic> j) => FreeItem(
        sku: j['sku'] as String,
        name: (j['name'] as String?) ?? '',
        image: j['image'] as String?,
        qty: (j['qty'] as num).toInt(),
        worth: _num(j['worth']),
        offer: (j['offer'] as String?) ?? '',
      );
}

/// The cart as the server will price the order: offers, free items, delivery and the total.
class CartQuote {
  const CartQuote({
    required this.subtotal,
    required this.discount,
    required this.itemsTotal,
    required this.deliveryFee,
    required this.total,
    required this.savings,
    this.lineDiscount = const {},
    this.lineOffer = const {},
    this.free = const [],
    this.offers = const [],
    this.cartOffer,
    this.cartDiscount = 0,
    this.code,
    this.codeStatus = 'none',
    this.codeMessage,
    this.hints = const [],
  });

  final double subtotal;
  final double discount;
  final double itemsTotal;
  final double deliveryFee;
  final double total;

  /// discount + what the free items are worth
  final double savings;
  final Map<String, double> lineDiscount;
  final Map<String, String> lineOffer;
  final List<FreeItem> free;

  /// the names of the offers used, with what each took off
  final List<({String title, double discount, int freeUnits})> offers;
  final String? cartOffer;
  final double cartDiscount;

  /// The coupon code, once it works; [codeStatus] 'none' | 'applied' | 'invalid' | 'not_eligible'.
  final String? code;
  final String codeStatus;
  final String? codeMessage;

  /// "Add 1 more Paneer to get 1 Dahi free"
  final List<String> hints;

  double get itemDiscount => discount - cartDiscount;

  factory CartQuote.fromJson(Map<String, dynamic> j) {
    final disc = <String, double>{};
    final off = <String, String>{};
    for (final l in (j['lines'] as List?) ?? const []) {
      final m = l as Map<String, dynamic>;
      final d = _num(m['discount']);
      if (d > 0) disc[m['sku'] as String] = d;
      if (m['offer'] is String) off[m['sku'] as String] = m['offer'] as String;
    }
    return CartQuote(
      subtotal: _num(j['subtotal']),
      discount: _num(j['discount']),
      itemsTotal: _num(j['itemsTotal']),
      deliveryFee: _num(j['deliveryFee']),
      total: _num(j['total']),
      savings: _num(j['savings']),
      lineDiscount: disc,
      lineOffer: off,
      free: [for (final f in (j['free'] as List?) ?? const []) FreeItem.fromJson(f as Map<String, dynamic>)],
      offers: [
        for (final o in (j['offers'] as List?) ?? const [])
          (title: (o as Map)['title'] as String? ?? '', discount: _num(o['discount']), freeUnits: (o['freeUnits'] as num?)?.toInt() ?? 0),
      ],
      cartOffer: j['cartOffer'] as String?,
      cartDiscount: _num(j['cartDiscount']),
      code: j['code'] as String?,
      codeStatus: (j['codeStatus'] as String?) ?? 'none',
      codeMessage: j['codeMessage'] as String?,
      hints: [for (final h in (j['hints'] as List?) ?? const []) h.toString()],
    );
  }
}

/// We deliver only in Raipur (Chhattisgarh): 4920xx.
bool isRaipurPincode(String p) => RegExp(r'^4920\d{2}$').hasMatch(p.trim());

/// What each side gets when a friend's first order is delivered.
class ReferralOffer {
  const ReferralOffer({required this.referrerAmount, required this.friendAmount, this.minOrder = 0});
  final double referrerAmount;
  final double friendAmount;
  final double minOrder;

  factory ReferralOffer.fromJson(Map<String, dynamic> j) => ReferralOffer(referrerAmount: _num(j['referrerAmount']), friendAmount: _num(j['friendAmount']), minOrder: _num(j['minOrder']));
}

class ReferredFriend {
  const ReferredFriend({required this.name, required this.rewarded, required this.amount, required this.joinedAt});
  final String name;
  final bool rewarded;
  final double amount;
  final DateTime joinedAt;
}

/// The customer's Refer & Earn: their code, what they earned and who joined.
class Referral {
  const Referral({required this.code, required this.earned, required this.friends, this.offer});
  final String code;
  final double earned;
  final List<ReferredFriend> friends;

  /// null while the office has it switched off
  final ReferralOffer? offer;

  factory Referral.fromJson(Map<String, dynamic> j) => Referral(
        code: (j['code'] as String?) ?? '',
        earned: _num(j['earned']),
        offer: j['offer'] is Map<String, dynamic> ? ReferralOffer.fromJson(j['offer'] as Map<String, dynamic>) : null,
        friends: [
          for (final f in ((j['friends'] as List?) ?? const []).cast<Map<String, dynamic>>())
            ReferredFriend(name: '${f['name']}', rewarded: f['rewarded'] == true, amount: _num(f['amount']), joinedAt: DateTime.tryParse('${f['joinedAt']}')?.toLocal() ?? DateTime.now()),
        ],
      );
}
