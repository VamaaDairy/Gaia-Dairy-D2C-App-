import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../models.dart';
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

/// How the customer's subscriptions are paid, and how long what is paid lasts.
class SubPay {
  const SubPay({required this.byWallet, required this.active, this.deliveriesLeft = 0, this.paidTill, this.reserved = 0, this.needed = 0, this.canRenew = true, this.renews = true, this.unpaid = false});

  /// true: the subscription's money is locked in the wallet; false: UPI Autopay packs.
  final bool byWallet;

  /// the customer has a subscription running
  final bool active;
  final int deliveriesLeft;

  /// the last delivery that is paid for
  final DateTime? paidTill;

  /// wallet: how much of the wallet is locked (reserved) for this subscription, unspendable on anything else
  final double reserved;

  /// wallet: how much more the balance needs so the next period can be locked (0 when it is enough)
  final double needed;

  /// wallet: the free balance covers the next period's lock
  final bool canRenew;

  /// autopay: renews by itself (false: cancelled, ends after the paid deliveries)
  final bool renews;

  /// autopay could not collect the last renewal
  final bool unpaid;

  static SubPay? fromJson(Object? v) {
    if (v is! Map) return null;
    final j = v.cast<String, dynamic>();
    DateTime? d(Object? x) => x is String ? parseYmd(x) : null;
    final w = j['wallet'], p = j['pack'];
    if (j['payBy'] == 'wallet') {
      final wm = w is Map ? w : const {};
      return SubPay(
        byWallet: true,
        active: j['active'] == true,
        // the locked amount and days left are the subscription's own, reported at the top level
        reserved: (j['reserved'] as num?)?.toDouble() ?? 0,
        deliveriesLeft: (j['daysLeft'] as num?)?.toInt() ?? (wm['deliveriesLeft'] as num?)?.toInt() ?? 0,
        paidTill: d(j['paidTill']) ?? d(wm['paidTill']),
        needed: (wm['needed'] as num?)?.toDouble() ?? 0,
        canRenew: wm['canRenew'] != false,
      );
    }
    return SubPay(
      byWallet: false,
      active: j['active'] == true,
      deliveriesLeft: p is Map ? (p['deliveriesLeft'] as num?)?.toInt() ?? 0 : 0,
      paidTill: p is Map ? d(p['paidTill']) : null,
      renews: p is Map ? p['renews'] != false : true,
      unpaid: p is Map && p['unpaid'] == true,
    );
  }
}

/// The signed-in customer's Gaia wallet: balance and history. Always asked fresh from the server, never kept.
class WalletState {
  const WalletState({this.balance, this.entries = const [], this.loading = false, this.error, this.topup, this.subPay});
  final double? balance;
  final List<WalletEntry> entries;
  final bool loading;
  final String? error;

  /// How much can be added at once; null while adding money is not available.
  final ({int min, int max})? topup;

  /// How the subscriptions are paid and till when; null when the server does not say.
  final SubPay? subPay;

  WalletState _busy({bool loading = false, String? error}) =>
      WalletState(balance: balance, entries: entries, topup: topup, subPay: subPay, loading: loading, error: error);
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
      subPay: j.containsKey('subscription') ? SubPay.fromJson(j['subscription']) : was.subPay,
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

  /// Pay the subscriptions from the wallet ([wallet] true) or by UPI Autopay. Returns the page to open in the UPI
  /// app when autopay has to be set up first. Throws [ApiException].
  Future<String?> payBy({required bool wallet}) async {
    final t = _token;
    if (t == null) throw ApiException('Please sign in again.');
    final j = await _api.setPayBy(t, wallet ? 'wallet' : 'autopay');
    state = WalletState(balance: state.balance, entries: state.entries, topup: state.topup, subPay: SubPay.fromJson(j));
    return j['url'] as String?;
  }
}
