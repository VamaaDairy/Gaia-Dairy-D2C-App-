import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../store/wallet.dart';
import '../theme.dart';


/// The Gaia wallet: what is in it, and every rupee that came in or went out. Pull down to refresh.
class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(walletProvider.notifier).refresh());
  }

  String _date(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${d.day} ${m[d.month - 1]} ${d.year}, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  @override
  Widget build(BuildContext context) {
    final w = ref.watch(walletProvider);
    final bal = w.balance;
    return Scaffold(
      appBar: AppBar(title: const Text('Gaia wallet', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
      body: RefreshIndicator(
        color: Brand.accent,
        onRefresh: () => ref.read(walletProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Balance', style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                bal == null
                    ? const SizedBox(height: 40, child: Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator()))
                    : Text(rupees(bal), style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -0.5, color: bal < 0 ? Brand.danger : Brand.ink)),
                const SizedBox(height: 6),
                Text(
                  bal != null && bal < 0
                      ? 'This amount is owed to Gaia from your earlier account.'
                      : 'Pay for orders with it at checkout. Refunds and cancelled wallet orders come back here.',
                  style: const TextStyle(color: Brand.muted, fontSize: 13.5, height: 1.4),
                ),
              ]),
            ),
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
                    Text(rupees(e.balanceAfter), style: const TextStyle(color: Brand.muted, fontSize: 12)),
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
