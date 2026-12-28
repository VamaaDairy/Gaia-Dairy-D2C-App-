import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../models.dart';
import '../store/subscriptions.dart';
import '../store/wallet.dart';
import '../subscription_widgets.dart';
import '../theme.dart';
import 'my_calendar_screen.dart';
import 'subscription_passbook.dart';

/// The Gaia wallet: what is in it, adding money by UPI, what is set aside for subscriptions, and every rupee that
/// came in or went out. Pull down to refresh.
class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  @override
  void initState() {
    super.initState();
    // also settles money added while the app was closed
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(walletProvider.notifier).refresh(check: true);
      ref.read(subscriptionsProvider.notifier).load();
    });
  }

  String _date(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${d.day} ${m[d.month - 1]} ${d.year}, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  bool _busy = false;

  Future<void> _addMoney() async {
    final w = ref.read(walletProvider);
    final limits = w.topup;
    if (limits == null) return;
    final amount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Brand.page,
      builder: (_) => _AddMoneySheet(min: limits.min, max: limits.max),
    );
    if (amount == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final added = await ref.read(walletProvider.notifier).add(amount);
      messenger.showSnackBar(SnackBar(
          content: Text(added ? '${rupees(amount)} added to your Gaia wallet.' : 'The payment did not go through. Nothing was added.')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Something went wrong. Please try again.')));
    }
    if (mounted) setState(() => _busy = false);
  }

  /// The money set aside for subscriptions paid from the wallet: how much, for how many deliveries, till when.
  List<Widget> _setAside(List<Subscription> subs) => [
        Container(height: 8, color: Brand.surface),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 2),
          child: Text('Set aside for subscriptions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Not part of the balance above. Each delivery is paid from it.', style: TextStyle(fontSize: 13.5, color: Brand.muted, height: 1.35)),
        ),
        for (final s in subs)
          InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyCalendarScreen())),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${shortName(s.name)}${s.size != null ? ' ${s.size}' : ''} × ${s.qty}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                    const SizedBox(height: 2),
                    Text('${deliveriesOf(s.left)} left${s.till != null ? ', ends after ${dayName(s.till!)}' : ''}', style: const TextStyle(fontSize: 13, color: Brand.muted)),
                  ]),
                ),
                const SizedBox(width: 12),
                Text(rupees(s.money!.left), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ]),
            ),
          ),
        const SizedBox(height: 8),
      ];

  @override
  Widget build(BuildContext context) {
    final w = ref.watch(walletProvider);
    final bal = w.balance;
    final setAside = [for (final s in ref.watch(subscriptionsProvider).subscriptions) if (s.byWallet && s.money != null && s.money!.left > 0) s];
    return Scaffold(
      appBar: AppBar(title: const Text('Gaia wallet', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
      body: RefreshIndicator(
        color: Brand.accent,
        onRefresh: () => Future.wait([ref.read(walletProvider.notifier).refresh(), ref.read(subscriptionsProvider.notifier).load()]),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Balance you can spend', style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                bal == null
                    ? const SizedBox(height: 40, child: Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator()))
                    : Text(rupees(bal), style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -0.5, color: bal < 0 ? Brand.danger : Brand.ink)),
                const SizedBox(height: 6),
                Text(
                  bal != null && bal < 0
                      ? 'This amount is owed to Gaia from your earlier account.'
                      : 'Pay for orders and subscriptions with it. Refunds and cancelled wallet orders come back here.',
                  style: const TextStyle(color: Brand.muted, fontSize: 13.5, height: 1.4),
                ),
                if (w.topup != null) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _addMoney,
                      icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.add_rounded),
                      label: const Text('Add money'),
                    ),
                  ),
                ],
              ]),
            ),
            if (setAside.isNotEmpty) ..._setAside(setAside),
            Container(height: 8, color: Brand.surface),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 6),
              child: Text('History', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            if (w.error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8), child: Text(w.error!, style: const TextStyle(color: Brand.danger))),
            if (bal != null && w.entries.isEmpty)
              const Padding(padding: EdgeInsets.fromLTRB(20, 12, 20, 24), child: Text('Nothing yet.', style: TextStyle(color: Brand.muted))),
            for (final e in w.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        [e.label, if (e.orderNo != null) e.orderNo!, if (e.complaintNo != null) e.complaintNo!].join(' · '),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                      ),
                      const SizedBox(height: 2),
                      Text(_date(e.at), style: const TextStyle(color: Brand.muted, fontSize: 12.5)),
                      if (e.note != null && e.note!.isNotEmpty)
                        Padding(padding: const EdgeInsets.only(top: 2), child: Text(e.note!, style: const TextStyle(color: Brand.muted, fontSize: 12.5))),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('${e.amount < 0 ? '−' : '+'}${rupees(e.amount.abs())}',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: e.amount < 0 ? Brand.ink : Brand.veg)),
                    Text('Balance ${rupees(e.balanceAfter)}', style: const TextStyle(color: Brand.muted, fontSize: 12)),
                  ]),
                ]),
              ),
              const Divider(height: 1, indent: 20),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// How much to add: a few round amounts (and what the next delivery needs), or any whole amount typed.
class _AddMoneySheet extends StatefulWidget {
  const _AddMoneySheet({required this.min, required this.max});
  final int min;
  final int max;

  @override
  State<_AddMoneySheet> createState() => _AddMoneySheetState();
}

class _AddMoneySheetState extends State<_AddMoneySheet> {
  final _amount = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _go() {
    final n = int.tryParse(_amount.text.trim());
    if (n == null || n < widget.min || n > widget.max) {
      setState(() => _error = 'Enter a whole amount from ${rupees(widget.min)} to ${rupees(widget.max)}.');
      return;
    }
    Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) {
    final picks = <int>{500, 1000, 2000}.where((n) => n >= widget.min && n <= widget.max).toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Add money', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('Paid by UPI. It is in your wallet as soon as the payment goes through.', style: TextStyle(color: Brand.muted, fontSize: 13.5, height: 1.4)),
        const SizedBox(height: 16),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: TextInputType.number,
          onChanged: (_) => _error == null ? null : setState(() => _error = null),
          onSubmitted: (_) => _go(),
          decoration: InputDecoration(labelText: 'Amount', prefixText: '₹ ', errorText: _error),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final n in picks) PillChoice(label: rupees(n), selected: _amount.text == '$n', onTap: () => setState(() => _amount.text = '$n')),
        ]),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _go, child: const Text('Pay with UPI'))),
      ]),
    );
  }
}
