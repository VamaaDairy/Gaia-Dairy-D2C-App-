import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import 'account.dart';
import 'core.dart';

/// One movement in the Gaia wallet.
class WalletEntry {
  const WalletEntry({required this.amount, required this.balanceAfter, required this.kind, required this.label, required this.at, this.orderNo, this.complaintNo, this.note});
  final double amount;
  final double balanceAfter;
  final String kind;
  final String label;
  final DateTime at;
  final String? orderNo;
  final String? complaintNo;
  final String? note;

  factory WalletEntry.fromJson(Map<String, dynamic> j) => WalletEntry(
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        balanceAfter: (j['balanceAfter'] as num?)?.toDouble() ?? 0,
        kind: '${j['kind'] ?? ''}',
        label: '${j['label'] ?? ''}',
        at: DateTime.tryParse('${j['at']}')?.toLocal() ?? DateTime.now(),
        orderNo: j['orderNo'] as String?,
        complaintNo: j['complaintNo'] as String?,
        note: j['note'] as String?,
      );
}

/// The signed-in customer's Gaia wallet: balance and history. Always asked fresh from the server, never kept.
class WalletState {
  const WalletState({this.balance, this.entries = const [], this.loading = false, this.error});
  final double? balance;
  final List<WalletEntry> entries;
  final bool loading;
  final String? error;
}

final walletProvider = NotifierProvider<WalletStore, WalletState>(WalletStore.new);

class WalletStore extends Notifier<WalletState> {
  Api get _api => ref.read(apiProvider);
  String? get _token => ref.read(vaultProvider).read(TokenVault.customer);

  @override
  WalletState build() {
    // a different customer (or none): forget the last one's wallet
    ref.watch(accountProvider.select((a) => a.signedIn));
    return const WalletState();
  }

  Future<void> refresh() async {
    final t = _token;
    if (t == null) {
      state = const WalletState();
      return;
    }
    state = WalletState(balance: state.balance, entries: state.entries, loading: true);
    try {
      final j = await _api.wallet(t);
      state = WalletState(
        balance: (j['balance'] as num?)?.toDouble() ?? 0,
        entries: [for (final e in (j['entries'] as List?) ?? const []) WalletEntry.fromJson(e as Map<String, dynamic>)],
      );
    } on ApiException catch (e) {
      state = WalletState(balance: state.balance, entries: state.entries, error: e.message);
    } catch (_) {
      state = WalletState(balance: state.balance, entries: state.entries, error: 'Could not load your wallet.');
    }
  }
}
