import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../complaints.dart';
import '../gaia_map.dart';
import '../invoice.dart';
import '../models.dart';
import '../store/account.dart';
import '../store/cart.dart';
import '../store/complaints.dart';
import '../store/catalog.dart';
import '../store/core.dart';
import '../store/map.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import 'invoice_screen.dart';
import 'cart_screen.dart';

/// One order: where it is now, what is in it, what it costs. Pull down to refresh the status.
class OrderScreen extends ConsumerStatefulWidget {
  const OrderScreen({super.key, required this.order, this.justPlaced = false});
  final Order order;
  final bool justPlaced;

  @override
  ConsumerState<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends ConsumerState<OrderScreen> {
  late Order _order = widget.order;
  String? _error;
  RoutePath? _route;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    ref.read(mapProvider.notifier).load();
    _loadRoute();
    // while the order is on its way, the status, the rider and the route stay current by themselves
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_order.isOpen) _refresh();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadRoute() async {
    final o = _order;
    final r = o.rider;
    if (!o.hasPin || r == null || !r.hasPosition || o.status != 'out_for_delivery') {
      if (_route != null && mounted) setState(() => _route = null);
      return;
    }
    try {
      final route = await ref.read(apiProvider).route(GeoPoint(r.lat!, r.lng!), GeoPoint(o.lat!, o.lng!));
      if (mounted) setState(() => _route = route);
    } catch (_) {
      // the map still shows both dots; the line is a bonus
    }
  }

  Future<void> _call(String phone) => launchUrl(Uri(scheme: 'tel', path: phone));

  Future<void> _refresh() async {
    try {
      final fresh = await ref.read(accountProvider.notifier).reload(_order);
      if (!mounted) return;
      setState(() {
        _order = fresh;
        _error = null;
      });
      _loadRoute();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not refresh. Check your connection.');
    }
  }

  bool _paying = false;

  /// Pays the order online now (Easebuzz checkout); the server confirms whether it went through.
  Future<void> _payNow() => _payWith((a) => a.payOnline(_order), failed: 'The payment did not go through. Try again, or pay in cash.');

  /// Gives up on paying online: the order goes ahead as cash on delivery.
  Future<void> _payCash() => _payWith((a) => a.payInCash(_order));

  Future<void> _payWith(Future<Order> Function(AccountStore a) job, {String? failed}) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _paying = true);
    try {
      final fresh = await job(ref.read(accountProvider.notifier));
      if (!mounted) return;
      setState(() => _order = fresh);
      if (fresh.status == 'awaiting_payment' && failed != null) messenger.showSnackBar(SnackBar(content: Text(failed)));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Something went wrong. Please try again.')));
    }
    if (mounted) setState(() => _paying = false);
  }

  /// Puts this order's items back in the cart (current prices) and opens it.
  void _orderAgain() {
    final menu = ref.read(catalogProvider);
    final cart = ref.read(cartProvider.notifier);
    var added = 0;
    for (final it in _order.items) {
      final p = menu.bySku(it.sku);
      if (p == null || !p.available) continue; // gone or out of stock
      for (var n = 0; n < it.qty; n++) {
        cart.add(p);
      }
      added++;
    }
    if (added == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('These items are not available right now.')));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CartScreen()));
  }

  String _clock(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _day(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final now = DateTime.now();
    if (d.year == now.year && d.month == now.month && d.day == now.day) return 'Today';
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final o = _order;
    final cancelled = o.status == 'cancelled';
    final delivered = o.status == 'delivered';
    final out = o.status == 'out_for_delivery';
    final r = o.rider;
    final eta = _route?.eta ?? '';
    final showMap = o.isOpen && o.status != 'placed' && o.hasPin;

    // the one line that matters, big - like the food apps do it
    final awaiting = o.status == 'awaiting_payment';
    final (String title, String sub) = switch (o.status) {
      'awaiting_payment' => ('Payment pending', 'Your order goes to the dairy as soon as the payment is through'),
      'placed' => (widget.justPlaced ? 'Order placed' : 'Order received', 'We will confirm it in a moment'),
      'confirmed' => ('Order confirmed', r != null ? '${r.name} will bring it to you' : 'Being packed for delivery'),
      'out_for_delivery' => (eta.isNotEmpty ? 'Arriving in $eta' : 'On the way', r != null ? '${r.name} is on the way to you' : 'Your order is on the way'),
      'delivered' => ('Delivered', o.deliveredAt != null ? '${_day(o.deliveredAt!)} at ${_clock(o.deliveredAt!)}' : 'Your order was delivered'),
      _ => ('Order cancelled', 'This order will not be delivered'),
    };

    Widget section(String t, {String? trailing}) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            // the website's display face, as the section titles elsewhere in the app
            Expanded(child: Text(t, style: const TextStyle(fontFamily: displayFont, fontSize: 21, color: Brand.accent, height: 1.1))),
            if (trailing != null) Text(trailing, style: const TextStyle(color: Brand.muted, fontSize: 13, fontWeight: FontWeight.w600)),
          ]),
        );
    Widget fact(IconData icon, String main, [String? more, Widget? end]) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: Brand.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(main, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.35)),
                if (more != null) Text(more, style: const TextStyle(fontSize: 13, color: Brand.muted, height: 1.4)),
              ]),
            ),
            if (end != null) end,
          ]),
        );
    final paid = o.paymentStatus == 'paid'
        ? (o.paymentMethod == 'online' ? 'Paid online' : o.paymentMethod == 'wallet' ? 'Paid from your Gaia wallet' : o.paymentMethod == 'autopay' ? 'Paid by autopay' : 'Paid in cash')
        : o.paymentStatus == 'refunded'
            ? (o.paymentMethod == 'wallet' ? 'Refunded to your Gaia wallet' : 'Refunded')
            : (cancelled
                ? 'Nothing to pay'
                : (awaiting ? 'Waiting for your payment' : (o.paymentMethod == 'autopay' ? 'Paid by autopay after delivery - nothing to pay at the door' : 'Pay in cash on delivery')));
    final canTip = r != null && (o.tip != null || o.tipAmounts.isNotEmpty);
    final showRider = r != null && (o.isOpen || delivered || canTip);

    return Scaffold(
      appBar: AppBar(
        title: Text('Order ${o.orderNo}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider()),
      ),
      body: RefreshIndicator(
        color: Brand.accent,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            if (showMap)
              // the order rests on the map's bottom edge like a sheet
              Stack(children: [
                GaiaMap(
                  // a big map: more than half the screen
                  height: (MediaQuery.sizeOf(context).height * 0.56).clamp(340.0, 600.0),
                  radius: 0,
                  // clear of the zoom buttons above and the sheet below
                  padding: const EdgeInsets.fromLTRB(56, 64, 72, 96),
                  route: _route?.points ?? const [],
                  markers: [
                    MapMarker.home(GeoPoint(o.lat!, o.lng!)),
                    if (out && r != null && r.hasPosition) MapMarker.rider(GeoPoint(r.lat!, r.lng!)),
                  ],
                ),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: -1,
                  child: SizedBox(
                    height: 25,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Brand.page,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                      ),
                    ),
                  ),
                ),
              ]),
            // status
            Padding(
              padding: EdgeInsets.fromLTRB(20, showMap ? 2 : 20, 20, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -0.4, height: 1.15, color: cancelled ? Brand.danger : (o.status == 'delivered' ? Brand.veg : Brand.ink))),
                const SizedBox(height: 4),
                Text(sub, style: const TextStyle(fontSize: 14.5, color: Brand.muted, fontWeight: FontWeight.w500)),
                if (awaiting) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _paying ? null : _payNow,
                    child: _paying
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : Text('Pay ${rupees(o.total)} now'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: _paying ? null : _payCash, child: const Text('Pay in cash on delivery instead')),
                ],
              ]),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: Text(_error!, style: const TextStyle(color: Brand.danger))),
            // the code for the door
            if (o.isOpen && o.deliveryOtp != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                child: Row(children: [
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Delivery code', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text('Share it when your order arrives', style: TextStyle(color: Brand.muted, fontSize: 13)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Text(o.deliveryOtp!.split('').join(' '), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 2)),
                ]),
              ),
            // the delivery partner: who it is, how it went, and a tip
            if (showRider)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(20)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (delivered)
                    _RateDelivery(order: o, onRated: (fresh) => setState(() => _order = fresh))
                  else
                    _RiderRow(
                      title: r.name,
                      sub: 'Your delivery partner',
                      end: r.phone.isEmpty
                          ? null
                          : IconButton.filled(
                              tooltip: 'Call ${r.name}',
                              onPressed: () => _call(r.phone),
                              style: IconButton.styleFrom(backgroundColor: Brand.accent, foregroundColor: Colors.white, fixedSize: const Size(44, 44)),
                              icon: const Icon(Icons.call_rounded, size: 20),
                            ),
                    ),
                  if (canTip) ...[
                    const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(color: Color(0xFFDDD8BC))),
                    _TipRider(key: const ValueKey('tip'), order: o, onTipped: (fresh) {
                      if (mounted) setState(() => _order = fresh);
                    }),
                  ],
                ]),
              ),
            // what's in it
            section('Your order', trailing: '${o.itemCount} ${o.itemCount == 1 ? 'item' : 'items'}'),
            for (final i in o.items)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
                child: Row(children: [
                  SizedBox(width: 54, height: 54, child: ProductImage(url: i.image, radius: 12, fit: BoxFit.contain, outlined: true)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(i.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      const SizedBox(height: 2),
                      Text(i.free ? '${i.qty} × free with an offer' : '${i.qty} × ${rupees(i.unitPrice)}', style: const TextStyle(color: Brand.muted, fontSize: 13)),
                    ]),
                  ),
                  i.free
                      ? const Text('Free', style: TextStyle(fontWeight: FontWeight.w600))
                      : LinePrice(total: i.lineTotal, discount: i.discount),
                ]),
              ),
            const Padding(padding: EdgeInsets.fromLTRB(20, 10, 20, 6), child: Divider()),
            _kv('Item total', rupees(o.subtotal)),
            if (o.discount > 0) _kv(o.couponCode != null ? 'Offer discount (${o.couponCode})' : 'Offer discount', '- ${rupees(o.discount)}'),
            _kv('Delivery fee', o.deliveryFee == 0 ? 'FREE' : rupees(o.deliveryFee), good: o.deliveryFee == 0),
            const SizedBox(height: 4),
            _kv('Total', rupees(o.total), bold: true),
            // the facts
            section('Delivery details'),
            fact(Icons.location_on_outlined, o.name, '${o.address}${o.pincode != null ? ' - ${o.pincode}' : ''}\n${o.phone}'),
            fact(Icons.payments_outlined, paid),
            fact(
              Icons.receipt_long_outlined,
              o.orderNo,
              'Placed ${_day(o.createdAt)}, ${_clock(o.createdAt)}',
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: o.orderNo));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Order number copied')));
                },
                child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.copy_rounded, size: 18, color: Brand.muted)),
              ),
            ),
            if (o.notes != null && o.notes!.trim().isNotEmpty) fact(Icons.sticky_note_2_outlined, o.notes!),
            if (delivered && ref.watch(accountProvider).signedIn)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => RaiseComplaintScreen(
                      backend: ref.read(complaintsProvider),
                      orderRef: o.orderNo,
                      orderLabel: 'Order ${o.orderNo} · ${_day(o.createdAt)}',
                      lines: [for (final i in o.items) ComplaintOrderLine(sku: i.sku, name: i.name, qty: i.qty, price: i.free ? 0 : (i.qty > 0 ? i.lineTotal / i.qty : i.unitPrice))],
                    ),
                  )),
                  icon: const Icon(Icons.support_agent_outlined, size: 20),
                  label: const Text('Report a problem'),
                ),
              ),
            if (Invoice.isBilled(o))
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => InvoicePreviewScreen(invoice: Invoice.forOrder(o)))),
                  icon: const Icon(Icons.request_quote_outlined, size: 20),
                  label: const Text('Download invoice'),
                ),
              ),
            const SizedBox(height: 28),
          ],
        ),
      ),
      bottomNavigationBar: widget.justPlaced
          ? StickyBar(child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Continue shopping')))
          : (!o.isOpen
              ? StickyBar(
                  child: FilledButton.icon(
                    onPressed: _orderAgain,
                    icon: const Icon(Icons.replay_rounded, size: 20),
                    label: const Text('Order again'),
                  ),
                )
              : null),
    );
  }

  Widget _kv(String k, String v, {bool bold = false, bool good = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text(k, style: TextStyle(color: bold ? Brand.ink : Brand.muted, fontWeight: bold ? FontWeight.w800 : FontWeight.w500, fontSize: bold ? 16 : 14))),
            const SizedBox(width: 12),
            Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w600, fontSize: bold ? 16.5 : 14, color: good ? Brand.veg : Brand.ink)),
          ],
        ),
      );
}


/// "How was your delivery?" - five stars for the delivery partner and an optional note, once the order is
/// delivered. Shows the stars given afterwards; tapping them again changes the rating.
class _RateDelivery extends ConsumerStatefulWidget {
  const _RateDelivery({required this.order, required this.onRated});
  final Order order;
  final ValueChanged<Order> onRated;

  @override
  ConsumerState<_RateDelivery> createState() => _RateDeliveryState();
}

class _RateDeliveryState extends ConsumerState<_RateDelivery> {
  late int _stars = widget.order.riderRating ?? 0;
  late final _note = TextEditingController(text: widget.order.riderRatingNote ?? '');
  bool _editing = false;
  bool _busy = false;
  String? _error;

  static const _words = ['', 'Poor', 'Could be better', 'Good', 'Very good', 'Excellent'];

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final fresh = await ref.read(accountProvider.notifier).rate(widget.order, _stars, _note.text.trim());
      widget.onRated(fresh);
      if (mounted) setState(() => _editing = false);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not send. Try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final rider = widget.order.rider!;
    final rated = widget.order.riderRating != null && !_editing;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _RiderRow(title: rated ? 'Thanks for rating' : 'How was your delivery?', sub: rated ? 'You rated ${rider.name}' : 'Rate ${rider.name}'),
        const SizedBox(height: 10),
        Row(children: [
          for (var i = 1; i <= 5; i++)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkResponse(
                radius: 24,
                onTap: _busy
                    ? null
                    : () => setState(() {
                          _stars = i;
                          _editing = true;
                        }),
                child: Icon(i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded, size: 36, color: i <= _stars ? Brand.accent : Brand.faint),
              ),
            ),
          const SizedBox(width: 6),
          if (_stars > 0) Expanded(child: Text(_words[_stars], style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.muted))),
        ]),
        if (rated && (widget.order.riderRatingNote ?? '').isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('"${widget.order.riderRatingNote}"', style: const TextStyle(color: Brand.muted, fontStyle: FontStyle.italic)),
        ],
        if (_editing) ...[
          const SizedBox(height: 14),
          TextField(
            controller: _note,
            maxLength: 300,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Add a note (optional)', counterText: ''),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Brand.danger))),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy || _stars == 0 ? null : _send,
            child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Text('Submit rating'),
          ),
        ],
      ]);
  }
}

/// The delivery partner's picture beside a line about them.
class _RiderRow extends StatelessWidget {
  const _RiderRow({required this.title, required this.sub, this.end});
  final String title;
  final String sub;
  final Widget? end;

  @override
  Widget build(BuildContext context) => Row(children: [
        SvgPicture.asset('assets/images/delivery_partner.svg', width: 52, height: 52),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5, height: 1.25)),
            Text(sub, style: const TextStyle(color: Brand.muted, fontSize: 13)),
          ]),
        ),
        if (end != null) end!,
      ]);
}

/// A kind word and a tip for the delivery partner, paid online: an amount, then pay. Once given, a thank-you.
class _TipRider extends ConsumerStatefulWidget {
  const _TipRider({super.key, required this.order, required this.onTipped});
  final Order order;
  final ValueChanged<Order> onTipped;

  @override
  ConsumerState<_TipRider> createState() => _TipRiderState();
}

class _TipRiderState extends ConsumerState<_TipRider> {
  final _own = TextEditingController();
  int? _chosen;
  bool _other = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  int? get _amount => _other ? int.tryParse(_own.text) : _chosen;

  Future<void> _give(int amount) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? problem;
    try {
      final fresh = await ref.read(accountProvider.notifier).tip(widget.order, amount);
      widget.onTipped(fresh);
      if (fresh.tip == null) problem = 'The payment did not go through. If money was taken, your tip will show here soon.';
    } on ApiException catch (e) {
      problem = e.message;
    } catch (_) {
      problem = 'Something went wrong. Pull down to refresh before you try again.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = problem;
      });
    }
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) => Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            color: selected ? Brand.accent : Brand.page,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _busy
                  ? null
                  : () => setState(() {
                        _error = null;
                        onTap();
                      }),
              child: SizedBox(
                height: 40,
                child: Center(child: Text(label, maxLines: 1, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: selected ? Colors.white : Brand.ink))),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final name = widget.order.rider!.name.trim().split(' ').first;
    final given = widget.order.tip;
    final amount = _amount;

    if (given != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Thank you for your kindness!', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        Text('Your ${rupees(given)} tip goes to $name in full.', style: const TextStyle(color: Brand.muted, fontSize: 13)),
      ]);
    }
    final pay = FilledButton(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 20), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      onPressed: _busy || amount == null || amount == 0 ? null : () => _give(amount),
      child: _busy
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
          : Text(amount == null || amount == 0 ? 'Pay' : 'Pay ${rupees(amount)} tip', style: const TextStyle(fontSize: 14.5)),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Say thank you to $name with a tip', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      Text('Come sun or rain, they reach you. All of it is theirs.', style: const TextStyle(color: Brand.muted, fontSize: 13, height: 1.35)),
      const SizedBox(height: 10),
      Row(children: [
        for (final a in widget.order.tipAmounts) ...[
          _choice(rupees(a), !_other && _chosen == a, () {
            _other = false;
            _chosen = _chosen == a ? null : a;
          }),
          const SizedBox(width: 6),
        ],
        _choice('Other', _other, () {
          _other = !_other;
          _chosen = null;
        }),
      ]),
      if (_other)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _own,
                autofocus: true,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                decoration: const InputDecoration(prefixText: '₹ ', hintText: 'Amount', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 11)),
                onChanged: (_) => setState(() => _error = null),
              ),
            ),
            const SizedBox(width: 8),
            pay,
          ]),
        )
      else if (_chosen != null)
        Padding(padding: const EdgeInsets.only(top: 10), child: SizedBox(width: double.infinity, child: pay)),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Brand.danger, fontSize: 13))),
    ]);
  }
}
