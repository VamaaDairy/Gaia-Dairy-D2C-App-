import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../models.dart';
import '../store/autopay.dart';
import '../theme.dart';
import '../ui.dart';
import '../milk_loader.dart';

const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "2026-11-03" as "Tue, 3 Nov" ([year]: "3 Nov 2029").
String _nice(String ymd, {bool year = false}) {
  final d = DateTime.tryParse(ymd);
  if (d == null) return ymd;
  return year ? '${d.day} ${_mon[d.month - 1]} ${d.year}' : '${_wd[d.weekday - 1]}, ${d.day} ${_mon[d.month - 1]}';
}

/// Autopay for subscriptions: set it up (UPI Autopay approved in the customer's UPI app, or eNACH from their bank
/// account), see its state and the recent debits. Pops with true when autopay is active, or when an eNACH mandate is
/// with the bank (the Subscribe screen waits for that: the subscription can start, deliveries follow the approval).
class AutopayScreen extends ConsumerStatefulWidget {
  const AutopayScreen({super.key, this.forSubscription = false});

  /// Opened from Subscribe: once active, it closes by itself and the subscription starts.
  final bool forSubscription;

  @override
  ConsumerState<AutopayScreen> createState() => _AutopayScreenState();
}

class _AutopayScreenState extends ConsumerState<AutopayScreen> with WidgetsBindingObserver {
  static const _limits = [500, 1000, 2000, 5000];
  int _limit = 2000;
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

  // back from the UPI app / Easebuzz's page: see what happened
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final info = await ref.read(autopayProvider.notifier).refresh();
    if (!mounted) return;
    if (info?.readyForSubscription == true && widget.forSubscription) {
      Navigator.of(context).pop(true);
      return;
    }
    // waiting for the UPI app: check again every few seconds for a couple of minutes (a bank takes days: no polling)
    _poll?.cancel();
    if (info?.state == 'pending' && info?.approving != true) {
      var n = 0;
      _poll = Timer.periodic(const Duration(seconds: 5), (t) {
        if (++n > 24) t.cancel();
        _load();
      });
    }
  }

  Future<void> _setUp() async {
    setState(() => _busy = true);
    try {
      await ref.read(autopayProvider.notifier).setUp(_limit);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(autopayProvider);
    final a = s.info;
    Widget body;
    if (a == null) {
      body = s.error != null
          ? ListView(children: [const SizedBox(height: 80), EmptyState(icon: Icons.cloud_off_rounded, title: 'Could not load autopay', message: s.error, action: 'Try again', onAction: _load)])
          : const Center(child: MilkLoader());
    } else {
      body = RefreshIndicator(
        color: Brand.accent,
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          _Status(a: a),
          const SizedBox(height: 18),
          if (!a.active && !a.approving) ..._setUpPart(a),
          if (a.unpaid > 0) _UnpaidCard(amount: a.unpaid),
          const SizedBox(height: 18),
          _HowItWorks(bank: a.bank),
          if (a.charges.isNotEmpty) ...[
            const SizedBox(height: 22),
            const Text('Recent payments', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Brand.ink)),
            const SizedBox(height: 8),
            for (final c in a.charges) _ChargeRow(c: c, bank: a.bank),
          ],
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: const Text('Autopay')), body: body);
  }

  List<Widget> _setUpPart(Autopay a) => [
        if (widget.forSubscription)
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Text('Subscriptions are paid by autopay - no cash at the door. Set it up once and your subscription starts.',
                style: TextStyle(fontSize: 15, color: Brand.ink, height: 1.4)),
          ),
        const Text('Daily limit', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Brand.ink)),
        const SizedBox(height: 4),
        const Text('The most that can ever be debited for one day. You are only charged for what is delivered.', style: TextStyle(fontSize: 13, color: Brand.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final l in _limits)
            ChoiceChip(
              label: Text(rupees(l.toDouble())),
              selected: _limit == l,
              showCheckmark: false,
              side: BorderSide(color: _limit == l ? Brand.accent : Brand.line, width: _limit == l ? 1.6 : 1),
              labelStyle: TextStyle(fontWeight: FontWeight.w700, color: _limit == l ? Brand.accent : Brand.muted),
              onSelected: (_) => setState(() => _limit = l),
            ),
        ]),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            onPressed: _busy || !a.available ? null : _setUp,
            icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.account_balance_rounded),
            label: Text(a.state == 'pending' ? 'Open the autopay page again' : 'Set up autopay'),
          ),
        ),
        if (!a.available)
          const Padding(padding: EdgeInsets.only(top: 8), child: Text('Autopay is not available right now. Please try again later.', style: TextStyle(color: Brand.muted, fontSize: 13))),
        const SizedBox(height: 8),
        const Text('Pick UPI (approve once in PhonePe, Google Pay, Paytm, BHIM ...) or your bank account (approve with net banking or a debit card; the bank takes up to 2 days).',
            style: TextStyle(fontSize: 13, color: Brand.muted, height: 1.4)),
      ];
}

class _Status extends StatelessWidget {
  const _Status({required this.a});
  final Autopay a;

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, text) = switch (a.state) {
      'active' => (Icons.verified_rounded, Brand.gaiaGreen, 'Autopay is on', 'Up to ${rupees(a.maxAmount ?? 0)} a day${_from(a)}${a.validTill != null ? ', valid till ${_nice(a.validTill!, year: true)}' : ''}.'),
      'pending' when a.bank => (Icons.hourglass_top_rounded, Brand.accent, 'Your bank is approving it', 'Banks take up to 2 days. Your subscription starts as soon as it is approved; we will let you know.'),
      'pending' => (Icons.hourglass_top_rounded, Brand.accent, 'Waiting for your UPI app', 'Approve the request in your UPI app. This page updates by itself.'),
      _ => (Icons.account_balance_wallet_outlined, Brand.muted, 'Autopay is off', 'Set it up once and your subscription is paid automatically, only for what is delivered.'),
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

String _from(Autopay a) {
  final who = a.bank ? a.bankAccount : a.upiHandle;
  return who != null && who.isNotEmpty ? ' from ${a.bank ? 'bank account ' : ''}$who' : '';
}

class _UnpaidCard extends StatelessWidget {
  const _UnpaidCard({required this.amount});
  final double amount;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFFDECEC), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const Icon(Icons.error_outline_rounded, color: Brand.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${rupees(amount)} could not be collected by autopay. Please call us on 8085959595 to pay; we will add paying here soon.',
                style: const TextStyle(color: Brand.danger, fontWeight: FontWeight.w600, height: 1.35)),
          ),
        ]),
      );
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.bank});
  final bool bank;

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
      step(Icons.local_shipping_outlined, 'We deliver your subscription. Skipped days and vacations cost nothing.'),
      if (bank) ...[
        step(Icons.account_balance_outlined, 'That evening the amount is sent to your bank; it is debited from your account the next morning.'),
        step(Icons.cancel_outlined, 'Stop any time: cancel the autopay with your bank.'),
      ] else ...[
        step(Icons.notifications_active_outlined, 'That evening your bank tells you the amount for the day.'),
        step(Icons.account_balance_outlined, 'The next evening it is debited from your account through UPI Autopay.'),
        step(Icons.cancel_outlined, 'Stop any time: cancel the autopay in your UPI app.'),
      ],
    ]);
  }
}

class _ChargeRow extends StatelessWidget {
  const _ChargeRow({required this.c, required this.bank});
  final AutopayCharge c;
  final bool bank;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (c.status) {
      'paid' => ('Paid', Brand.gaiaGreen),
      'unpaid' => ('Not collected', Brand.danger),
      'notified' || 'presenting' => ('Debit due', Brand.accent),
      'pending' when bank => ('Debit due', Brand.accent),
      _ => ('Bank to be notified', Brand.muted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.day != null ? 'Delivery of ${_nice(c.day!)}' : c.orderNo, style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.ink)),
            Text(c.orderNo, style: const TextStyle(fontSize: 12, color: Brand.muted)),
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
