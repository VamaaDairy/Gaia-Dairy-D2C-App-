import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../models.dart';
import '../store/autopay.dart';
import '../theme.dart';
import '../ui.dart';
import '../milk_loader.dart';
import '../subscription_widgets.dart' show PackPeriodChoice, niceDate;

const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "2026-11-03" as "Tue, 3 Nov" ([year]: "3 Nov 2029").
String _nice(String ymd, {bool year = false}) {
  final d = DateTime.tryParse(ymd);
  if (d == null) return ymd;
  return year ? '${d.day} ${_mon[d.month - 1]} ${d.year}' : '${_wd[d.weekday - 1]}, ${d.day} ${_mon[d.month - 1]}';
}

/// The subscription's payments (UPI Autopay): paid deliveries left, the next payment, the period each one covers,
/// and the recent ones. Autopay itself is set up while subscribing - this screen only offers "Pay" when the first
/// payment was not made, and "Try again" when a later one could not be collected.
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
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
    if (s == AppLifecycleState.resumed) _load();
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
          if (!a.active) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: _busy || !a.available ? null : () => _run(() => ref.read(autopayProvider.notifier).pay()),
                icon: const Icon(Icons.account_balance_rounded),
                label: const Text('Pay with UPI'),
              ),
            ),
          ],
          if (a.pack != null) ...[
            const SizedBox(height: 12),
            _PackCard(
              pack: a.pack!,
              period: a.period,
              busy: _busy,
              onRetry: a.active ? () => _run(() => ref.read(autopayProvider.notifier).retry(), done: 'Sent again. It goes to your bank tonight.') : null,
              onPeriod: () => _changePeriod(a),
            ),
          ],
          const SizedBox(height: 18),
          const _HowItWorks(),
          if (a.charges.isNotEmpty) ...[
            const SizedBox(height: 22),
            const Text('Payments', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Brand.ink)),
            const SizedBox(height: 8),
            for (final c in a.charges) _ChargeRow(c: c),
          ],
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: const Text('Subscription payments')), body: body);
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.a});
  final Autopay a;

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, text) = switch (a.state) {
      'active' => (Icons.verified_rounded, Brand.gaiaGreen, 'Autopay is on', 'Paid by UPI Autopay${a.upiHandle != null && a.upiHandle!.isNotEmpty ? ' from ${a.upiHandle}' : ''}${a.validTill != null ? ', valid till ${_nice(a.validTill!, year: true)}' : ''}.'),
      'pending' => (Icons.hourglass_top_rounded, Brand.accent, 'Waiting for your UPI app', 'Approve and pay in your UPI app. This page updates by itself.'),
      _ => (Icons.account_balance_wallet_outlined, Brand.danger, 'Not paid yet', 'Your deliveries start once the first payment is made in your UPI app.'),
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: Brand.line)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color == Brand.muted ? Brand.ink : color)),
            const SizedBox(height: 4),
            Text(text, style: const TextStyle(fontSize: 14, color: Brand.muted, height: 1.35)),
          ]),
        ),
      ]),
    );
  }
}

/// The paid deliveries left, the next payment, and "Try again" when the last one could not be collected.
class _PackCard extends StatelessWidget {
  const _PackCard({required this.pack, required this.period, required this.busy, required this.onPeriod, this.onRetry});
  final SubPack pack;
  final PackPeriod period;
  final bool busy;
  final VoidCallback onPeriod;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final o = pack.open;
    final next = o == null
        ? null
        : o.status == 'pending'
            ? 'Next payment: ${rupees(o.amount)} for ${o.days} deliveries, going to your bank soon.'
            : 'Next payment: ${rupees(o.amount)} for ${o.days} deliveries, with your bank now.';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: pack.unpaid ? Brand.danger : Brand.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${pack.daysLeft} paid ${pack.daysLeft == 1 ? 'delivery' : 'deliveries'} left',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Brand.ink)),
        if (pack.paidTill != null) ...[
          const SizedBox(height: 2),
          Text('Paid till ${niceDate(pack.paidTill!)}, as your plan stands. Skipped days are not used up.', style: const TextStyle(fontSize: 13, color: Brand.muted, height: 1.35)),
        ],
        if (next != null) ...[
          const SizedBox(height: 8),
          Text(next, style: const TextStyle(fontSize: 13.5, color: Brand.ink, height: 1.35)),
        ],
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: Text('Each payment covers ${period.label}', style: const TextStyle(fontSize: 13.5, color: Brand.ink))),
          TextButton(onPressed: busy ? null : onPeriod, child: const Text('Change')),
        ]),
        if (pack.unpaid) ...[
          const SizedBox(height: 10),
          const Text('We could not collect your last payment. Deliveries stop once the paid ones are used.',
              style: TextStyle(fontSize: 13.5, color: Brand.danger, fontWeight: FontWeight.w600, height: 1.35)),
          if (onRetry != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton(onPressed: busy ? null : onRetry, child: const Text('Try again')),
            ),
          ],
        ],
      ]),
    );
  }
}


class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    Widget step(IconData i, String t) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 20, color: Brand.accent),
            const SizedBox(width: 10),
            Expanded(child: Text(t, style: const TextStyle(fontSize: 14, color: Brand.ink, height: 1.35))),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('How it works', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Brand.ink)),
      const SizedBox(height: 10),
      step(Icons.account_balance_outlined, 'You pay for the period you chose, all its deliveries at once, by UPI Autopay.'),
      step(Icons.local_shipping_outlined, 'Skipped days and vacations are not used up: your paid deliveries last until they are done.'),
      step(Icons.autorenew_rounded, 'A few days before they run out, the next period is paid by itself. Your bank tells you the amount a day before.'),
      step(Icons.cancel_outlined, 'Stop the subscription any time: the deliveries you paid for still come, then it ends. No more payments.'),
    ]);
  }
}

class _ChargeRow extends StatelessWidget {
  const _ChargeRow({required this.c});
  final AutopayCharge c;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (c.status) {
      'paid' => ('Paid', Brand.gaiaGreen),
      'unpaid' => ('Not collected', Brand.danger),
      _ when c.pack => ('Payment due', Brand.accent),
      'notified' || 'presenting' => ('Debit due', Brand.accent),
      _ => ('Bank to be notified', Brand.muted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.pack ? '${c.days ?? 30} deliveries' : (c.day != null ? 'Delivery of ${_nice(c.day!)}' : c.orderNo), style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.ink)),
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
