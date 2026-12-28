import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../models.dart';
import '../store/autopay.dart';
import '../theme.dart';
import '../ui.dart';
import '../milk_loader.dart';
import '../store/subscriptions.dart';
import '../subscription_widgets.dart' show PackPeriodChoice, niceDate;
import 'subscription_passbook.dart';

/// UPI Autopay: is it on, when each subscription renews and for how much, how long a payment covers, and the payments
/// made. Autopay itself is set up while subscribing - this screen only offers "Pay" when it is off, and "Try again" when
/// a payment could not be collected.
class AutopayScreen extends ConsumerStatefulWidget {
  const AutopayScreen({super.key});

  @override
  ConsumerState<AutopayScreen> createState() => _AutopayScreenState();
}

class _AutopayScreenState extends ConsumerState<AutopayScreen> with WidgetsBindingObserver {
  bool _busy = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _load();
      ref.read(subscriptionsProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // back from the UPI app: see what happened
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) return;
    _load();
    ref.read(subscriptionsProvider.notifier).load();
  }

  Future<void> _load() async {
    final info = await ref.read(autopayProvider.notifier).refresh();
    if (!mounted) return;
    // waiting for the UPI app: check again every few seconds for a couple of minutes
    _poll?.cancel();
    if (info?.state == 'pending') {
      var n = 0;
      _poll = Timer.periodic(const Duration(seconds: 5), (t) {
        if (++n > 24) t.cancel();
        _load();
      });
    }
  }

  Future<void> _run(Future<void> Function() f, {String? done}) async {
    setState(() => _busy = true);
    try {
      await f();
      if (done != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
    if (mounted) setState(() => _busy = false);
  }

  /// How long each payment covers, from the next one on.
  Future<void> _changePeriod(Autopay a) async {
    var picked = a.period;
    final from = a.pack?.paidTill ?? DateTime.now();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Pay for', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Each payment covers every delivery in this period. It applies from your next payment.', style: TextStyle(fontSize: 13, color: Brand.muted, height: 1.35)),
            const SizedBox(height: 14),
            PackPeriodChoice(value: picked, from: from, onChanged: (p) => set(() => picked = p)),
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save'))),
          ]),
        ),
      ),
    );
    if (ok != true || picked == a.period || !mounted) return;
    await _run(() => ref.read(autopayProvider.notifier).setPeriod(picked));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(autopayProvider);
    final a = s.info;
    final subs = [for (final x in ref.watch(subscriptionsProvider).subscriptions) if (!x.byWallet) x];
    Widget body;
    if (a == null) {
      body = s.error != null
          ? ListView(children: [const SizedBox(height: 80), EmptyState(icon: Icons.cloud_off_rounded, title: 'Could not load payments', message: s.error, action: 'Try again', onAction: _load)])
          : const Center(child: MilkLoader());
    } else {
      body = RefreshIndicator(
        color: Brand.accent,
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          _Status(a: a),
          if (!a.active && subs.any((x) => x.renews && !x.paused))
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: FilledButton(onPressed: _busy || !a.available ? null : () => _run(() => ref.read(autopayProvider.notifier).pay()), child: const Text('Pay with UPI')),
            ),
          if (subs.isNotEmpty) ...[
            _title('Next renewal'),
            for (final (i, x) in subs.indexed) ...[if (i > 0) const Divider(height: 1), _Renewal(sub: x)],
            if (a.active && subs.any((x) => x.pack?.unpaid ?? false))
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 8),
                child: FilledButton(
                  onPressed: _busy ? null : () => _run(() => ref.read(autopayProvider.notifier).retry(), done: 'Sent again. It goes to your bank tonight.'),
                  child: const Text('Try again'),
                ),
              ),
            const Divider(height: 1),
            Row(children: [
              Expanded(child: Text('Each payment covers ${a.period.label}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600))),
              TextButton(onPressed: _busy ? null : () => _changePeriod(a), child: const Text('Change', style: TextStyle(fontWeight: FontWeight.w700))),
            ]),
            const Text('Your bank tells you the amount a day before. Skipped days are not used up. Stop any time: the money left goes to your Gaia wallet.',
                style: TextStyle(fontSize: 13, color: Brand.muted, height: 1.4)),
          ],
          if (a.charges.isNotEmpty) ...[
            _title('Payments'),
            for (final (i, c) in a.charges.indexed) ...[if (i > 0) const Divider(height: 1), _ChargeRow(c: c)],
          ],
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: const Text('Autopay')), body: body);
  }
}

Widget _title(String t) => Padding(padding: const EdgeInsets.only(top: 26, bottom: 4), child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)));

class _Status extends StatelessWidget {
  const _Status({required this.a});
  final Autopay a;

  @override
  Widget build(BuildContext context) {
    final till = a.validTill == null ? null : DateTime.tryParse(a.validTill!);
    final (title, text) = switch (a.state) {
      'active' => ('Autopay is on', ['Paid by UPI${a.upiHandle != null && a.upiHandle!.isNotEmpty ? ' from ${a.upiHandle}' : ''}', if (till != null) 'valid till ${niceDate(till)}'].join(', ')),
      'pending' => ('Waiting for your UPI app', 'Approve and pay in your UPI app. This page updates by itself.'),
      _ => ('Autopay is off', 'Approve and pay in your UPI app to keep your subscription going.'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 8),
      Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
      const SizedBox(height: 2),
      Text(text, style: const TextStyle(fontSize: 14, color: Brand.muted, height: 1.35)),
    ]);
  }
}

/// One subscription: when it renews, how much that takes and for how many deliveries.
class _Renewal extends StatelessWidget {
  const _Renewal({required this.sub});
  final Subscription sub;

  @override
  Widget build(BuildContext context) {
    final r = sub.renewal, unpaid = sub.pack?.unpaid ?? false;
    final when = unpaid
        ? 'The last payment could not be collected'
        : !sub.renews
            ? 'Stopped, will not renew'
            : sub.paused
                ? 'Paused'
                : r == null
                    ? 'Nothing to renew'
                    : !sub.started
                        ? 'First payment, for ${deliveriesOf(r.days)}'
                        : r.on == null
                            ? 'Being paid now, for ${deliveriesOf(r.days)}'
                            : 'Around ${dayName(r.on!)}, for ${deliveriesOf(r.days)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${shortName(sub.name)}${sub.size != null ? ' ${sub.size}' : ''} × ${sub.qty}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(when, style: TextStyle(fontSize: 13, color: unpaid ? Brand.danger : Brand.muted, height: 1.35)),
            if (sub.started && sub.till != null) Text('Paid till ${dayName(sub.till!)}, ${deliveriesOf(sub.left)} left', style: const TextStyle(fontSize: 13, color: Brand.muted, height: 1.35)),
          ]),
        ),
        if (r != null && sub.renews) ...[const SizedBox(width: 12), Text(rupees(r.amount), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))],
      ]),
    );
  }
}

class _ChargeRow extends StatelessWidget {
  const _ChargeRow({required this.c});
  final AutopayCharge c;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (c.status) {
      'paid' => ('Paid', Brand.veg),
      'unpaid' => ('Not collected', Brand.danger),
      _ => ('On its way', Brand.muted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.pack ? deliveriesOf(c.days ?? 30) : (c.day != null && DateTime.tryParse(c.day!) != null ? 'Delivery of ${dayName(DateTime.parse(c.day!))}' : c.orderNo), style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.ink)),
            Text(c.pack ? (c.paidAt != null ? 'Paid ${niceDate(c.paidAt!)}' : 'Subscription payment') : c.orderNo, style: const TextStyle(fontSize: 12, color: Brand.muted)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(rupees(c.amount), style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.ink)),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
        ]),
      ]),
    );
  }
}
