import 'package:flutter/material.dart';

import '../models.dart';
import '../subscription_widgets.dart';
import '../theme.dart';
import '../widgets.dart';

/// "Gaia Toned Milk" is "Toned Milk" here: every product is Gaia's.
String shortName(String name) => name.replaceFirst(RegExp(r'^gaia\s+', caseSensitive: false), '');

/// "Tue, 29 Dec"
String dayName(DateTime d) => '${weekdayShort[d.weekday - 1]}, ${d.day} ${monthShort[d.month - 1]}';

/// "Today", "Tomorrow" or "Tue, 29 Dec"
String nearDay(DateTime d) {
  final n = dayOnly(DateTime.now());
  if (sameDay(d, n)) return 'Today';
  if (sameDay(d, DateTime(n.year, n.month, n.day + 1))) return 'Tomorrow';
  return dayName(d);
}

String deliveriesOf(int n) => '$n ${n == 1 ? 'delivery' : 'deliveries'}';
String packetsOf(int n) => '$n ${n == 1 ? 'packet' : 'packets'}';

/// The next day something paid for comes, and what comes.
class NextDelivery extends StatelessWidget {
  const NextDelivery({super.key, required this.subs, required this.day, required this.onOpen});
  final List<Subscription> subs;
  final SubDay? Function(DateTime) day;
  final ValueChanged<DateTime> onOpen;

  @override
  Widget build(BuildContext context) {
    final rows = [for (final s in subs) for (final c in s.money?.coming ?? const <ComingDelivery>[]) (s: s, c: c)]..sort((a, b) => a.c.day.compareTo(b.c.day));
    if (rows.isEmpty) return const SizedBox(height: 4);
    final next = rows.first.c.day;
    final items = rows.where((r) => sameDay(r.c.day, next)).toList();
    final editable = day(next)?.editable ?? false;
    const soft = Color(0xCCF7F5E8);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      child: Material(
        color: Brand.accent,
        borderRadius: BorderRadius.circular(Brand.radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(Brand.radius),
          onTap: () => onOpen(next),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Next delivery', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: soft)),
              Text(nearDay(next), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.25, color: Brand.page)),
              const SizedBox(height: 6),
              for (final r in items)
                Text('${shortName(r.s.name)}${r.s.size != null ? ' ${r.s.size}' : ''} × ${r.c.qty}', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, height: 1.4, color: Brand.page)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: Text(items.any((r) => r.c.ordered) || !editable ? 'Ordered and already paid' : 'Already paid. Change it until 9 PM ${nearDay(next) == 'Tomorrow' ? 'today' : 'the evening before'}', style: const TextStyle(fontSize: 13, height: 1.35, color: soft)),
                ),
                const SizedBox(width: 10),
                Text(editable ? 'Change' : 'View', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Brand.page)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One subscription: what comes, how many deliveries are left and till when, the sums, each coming delivery with the
/// money left after it, and what happens at the end (autopay renews; the wallet's ends).
class SubscriptionPassbook extends StatefulWidget {
  const SubscriptionPassbook({
    super.key,
    required this.sub,
    required this.autopay,
    required this.open,
    required this.showAddress,
    required this.onDay,
    required this.onQty,
    required this.onStop,
    required this.onResume,
    required this.onPay,
    required this.onPayments,
  });
  final Subscription sub;
  final Autopay? autopay;

  /// the sums and the deliveries are open from the start
  final bool open;
  final bool showAddress;
  final ValueChanged<DateTime> onDay;
  final VoidCallback onQty, onStop, onResume, onPay, onPayments;

  @override
  State<SubscriptionPassbook> createState() => _SubscriptionPassbookState();
}

class _SubscriptionPassbookState extends State<SubscriptionPassbook> {
  static const _few = 5;
  late bool _open = widget.open;
  bool _all = false;

  Widget _heading(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
      );

  Widget _sum(String label, String value, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: strong ? FontWeight.w800 : FontWeight.w500, color: strong ? Brand.ink : Brand.muted))),
          const SizedBox(width: 12),
          Text(value, style: TextStyle(fontSize: strong ? 16 : 14, fontWeight: strong ? FontWeight.w800 : FontWeight.w700)),
        ]),
      );

  Widget _figure(String value, String label) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, maxLines: 1, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.2))),
          Text(label, style: const TextStyle(fontSize: 12.5, color: Brand.muted)),
        ]),
      );

  /// What happens when the money is used, in one title and one line.
  ({String title, String text, bool warn, String? pay})? _end() {
    final s = widget.sub, a = widget.autopay, r = s.renewal;
    final on = a?.active ?? false;
    if (s.paused) return (title: 'Paused', text: 'Nothing is delivered until you resume it.', warn: false, pay: null);
    if (!s.byWallet && s.renews) {
      if (s.pack?.unpaid ?? false) {
        return (title: 'Payment failed', text: 'We could not collect your last payment.${s.left > 0 ? ' Deliveries stop after ${dayName(s.till!)}.' : ''}', warn: true, pay: on ? 'Try again' : 'Pay with UPI');
      }
      if (!s.started) {
        if (a?.state == 'pending') return (title: 'Waiting for your UPI app', text: 'Approve and pay there. Your deliveries start once it is paid.', warn: false, pay: null);
        if (on) return (title: 'First payment is on its way', text: 'It is taken by UPI Autopay. Your deliveries start once it is paid.', warn: false, pay: null);
        return (title: 'Pay to start your deliveries', text: r != null ? '${rupees(r.amount)} for ${deliveriesOf(r.days)}, by UPI Autopay.' : 'Pay by UPI Autopay in your UPI app.', warn: true, pay: 'Pay with UPI');
      }
      if (r != null) {
        final sum = '${rupees(r.amount)} for the next ${deliveriesOf(r.days)}';
        if (a != null && !on && a.state != 'pending') {
          return (title: 'Autopay is off', text: 'Pay $sum to keep it going${s.till != null ? ' after ${dayName(s.till!)}' : ''}.', warn: true, pay: 'Pay with UPI');
        }
        return r.on == null
            ? (title: 'Renewing now', text: '$sum, being paid by UPI Autopay.', warn: false, pay: null)
            : (title: 'Renews by itself around ${dayName(r.on!)}', text: '$sum, by UPI Autopay.', warn: false, pay: null);
      }
    }
    if (s.till == null) return null;
    if (!s.renews) return (title: 'Stopped, ends after ${dayName(s.till!)}', text: 'The deliveries you paid for still come.${s.byWallet ? '' : ' No more payments are taken.'}', warn: false, pay: null);
    if (s.byWallet) return (title: 'Ends after ${dayName(s.till!)}', text: 'Paid from your Gaia wallet. To continue, add money and subscribe again.', warn: false, pay: null);
    return (title: 'Ends after ${dayName(s.till!)}', text: 'That is the last delivery of your plan.', warn: false, pay: null);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sub, m = s.money, end = _end();
    final coming = m?.coming ?? const <ComingDelivery>[];
    final total = (m?.usedDays ?? 0) + s.left;
    final plus = s.each != null && s.price != null && s.each! > s.price! * s.qty + 0.004;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ProductImage(url: s.image, size: 52, radius: 12, fit: BoxFit.contain, outlined: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${shortName(s.name)}${s.size != null ? ' ${s.size}' : ''}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.25)),
              Text('${packetsOf(s.qty)}, ${s.plan.describe.toLowerCase() == 'every day' ? 'every day' : s.plan.describe}', style: const TextStyle(fontSize: 14, color: Brand.muted)),
              if (s.plan.start.isAfter(dayOnly(DateTime.now()))) Text('Starts ${dayName(s.plan.start)}', style: const TextStyle(fontSize: 13.5, color: Brand.muted)),
              if (s.plan.end != null) Text('Plan ends ${dayName(s.plan.end!)}', style: const TextStyle(fontSize: 13.5, color: Brand.muted)),
              if (widget.showAddress && s.address != null) Text('To ${s.address}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: Brand.muted, height: 1.35)),
            ]),
          ),
        ]),
        if (s.outOfStock)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('Out of stock. Deliveries start again by themselves when it is back; your money waits for them.', style: TextStyle(fontSize: 13.5, color: Brand.danger, height: 1.35)),
          ),
        if (s.started) ...[
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _figure('${s.left}', s.left == 1 ? 'Delivery left' : 'Deliveries left'),
            if (m != null) _figure(rupees(m.left), 'Money left'),
            if (s.till != null) _figure('${s.till!.day} ${monthShort[s.till!.month - 1]}', 'Paid till'),
          ]),
          if (m != null && total > 0) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: m.usedDays / total, minHeight: 7, color: Brand.accent, backgroundColor: Brand.surface),
            ),
            const SizedBox(height: 5),
            Text('${m.usedDays} of $total delivered', style: const TextStyle(fontSize: 12.5, color: Brand.muted)),
          ],
        ],
        if (end != null) ...[
          const SizedBox(height: 14),
          Text(end.title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: end.warn ? Brand.danger : Brand.ink)),
          const SizedBox(height: 1),
          Text(end.text, style: const TextStyle(fontSize: 13.5, color: Brand.muted, height: 1.35)),
          if (end.pay != null)
            Padding(padding: const EdgeInsets.only(top: 10), child: FilledButton(onPressed: widget.onPay, child: Text(end.pay!))),
        ],
        if (m != null && _open) ...[
          _heading('Your money'),
          if (s.each != null && s.price != null) _sum('One delivery: ${s.qty} × ${rupees(s.price!)}${plus ? ' + delivery' : ''}', rupees(s.each!)),
          _sum(s.byWallet ? 'Paid from Gaia wallet' : 'Paid by UPI Autopay', rupees(m.paid)),
          if (m.usedDays > 0) _sum('${deliveriesOf(m.usedDays)} received', '− ${rupees(m.used)}'),
          const Divider(height: 14),
          _sum('Money left', rupees(m.left), strong: true),
          if (coming.isNotEmpty) ...[
            _heading('Upcoming deliveries'),
            for (final (i, c) in coming.take(_all ? coming.length : _few).indexed) ...[
              if (i > 0) const Divider(height: 1),
              InkWell(
                onTap: () => widget.onDay(c.day),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(nearDay(c.day), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                        Text('${packetsOf(c.qty)}${c.ordered ? ', ordered' : ''}', style: const TextStyle(fontSize: 13, color: Brand.muted)),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(rupees(c.amount), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                      Text('${rupees(c.left)} left', style: const TextStyle(fontSize: 13, color: Brand.muted)),
                    ]),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right_rounded, size: 20, color: Brand.faint),
                  ]),
                ),
              ),
            ],
            if (coming.length > _few)
              TextButton(
                onPressed: () => setState(() => _all = !_all),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text(_all ? 'Show fewer' : 'Show all ${coming.length} deliveries', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
          ],
          if (!s.byWallet)
            TextButton(
              onPressed: widget.onPayments,
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              child: const Text('Renewal and payments', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
        ],
        if (m != null && !widget.open)
          TextButton(
            onPressed: () => setState(() => _open = !_open),
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: Text(_open ? 'Hide details' : 'See money and upcoming deliveries', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        const SizedBox(height: 14),
        Row(children: [
          _Act(label: 'Change quantity', onTap: widget.onQty),
          // no Pause: skipping days and Vacation cover a break. One paused earlier can still be resumed.
          if (s.paused || !s.renews) ...[const SizedBox(width: 8), _Act(label: s.paused ? 'Resume' : 'Keep it', onTap: widget.onResume)],
          if (s.renews) ...[const SizedBox(width: 8), _Act(label: 'Stop', color: Brand.danger, onTap: widget.onStop)],
        ]),
      ]),
    );
  }
}

class _Act extends StatelessWidget {
  const _Act({required this.label, required this.onTap, this.color = Brand.ink});
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            side: const BorderSide(color: Brand.line),
          ),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
        ),
      );
}
