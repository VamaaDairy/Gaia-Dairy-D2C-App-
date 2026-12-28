import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../payments.dart';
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
  const WalletState({this.balance, this.entries = const [], this.loading = false, this.error, this.topup, this.byWallet = false});
  final double? balance;
  final List<WalletEntry> entries;
  final bool loading;
  final String? error;

  /// How much can be added at once; null while adding money is not available.
  final ({int min, int max})? topup;

  /// The last subscription was paid from the wallet: offered first for the next one.
  final bool byWallet;

  WalletState _busy({bool loading = false, String? error}) =>
      WalletState(balance: balance, entries: entries, topup: topup, byWallet: byWallet, loading: loading, error: error);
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

  static WalletState _read(Map<String, dynamic> j, {required WalletState was}) {
    final u = j['topup'];
    return WalletState(
      balance: (j['balance'] as num?)?.toDouble() ?? 0,
      entries: [for (final e in (j['entries'] as List?) ?? const []) WalletEntry.fromJson(e as Map<String, dynamic>)],
      // the reply to a payment check has the wallet only: keep what we knew
      topup: j.containsKey('topup') ? (u is Map ? (min: (u['min'] as num).toInt(), max: (u['max'] as num).toInt()) : null) : was.topup,
      byWallet: j.containsKey('subscription') ? (j['subscription'] is Map && (j['subscription'] as Map)['payBy'] == 'wallet') : was.byWallet,
    );
  }

  /// [check]: also settle money added lately that was never confirmed (the app was closed while paying).
  Future<void> refresh({bool check = false}) async {
    final t = _token;
    if (t == null) {
      state = const WalletState();
      return;
    }
    state = state._busy(loading: true);
    try {
      state = _read(await _api.wallet(t, check: check), was: state);
    } on ApiException catch (e) {
      state = state._busy(error: e.message);
    } catch (_) {
      state = state._busy(error: 'Could not load your wallet.');
    }
  }

  /// Adds [amount] rupees: the Easebuzz checkout opens (UPI), then our server asks Easebuzz how it went. True when
  /// the money is in the wallet; false when it was not paid (or not confirmed yet). Throws [ApiException].
  Future<bool> add(int amount) async {
    final t = _token;
    if (t == null) throw ApiException('Please sign in again.');
    final s = await _api.startTopup(t, amount);
    final said = await ref.read(checkoutProvider)(s.accessKey, s.mode);
    var r = await _api.checkTopup(t, s.txnid);
    for (var i = 0; i < 3 && !r.added && (said ?? '').contains('success'); i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      r = await _api.checkTopup(t, s.txnid);
    }
    state = _read(r.wallet, was: state);
    await refresh();
    return r.added;
  }
}
