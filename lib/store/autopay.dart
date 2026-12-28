import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import 'account.dart';
import 'core.dart';

/// The signed-in customer's UPI Autopay (subscriptions are paid by it). Not kept on the phone: always asked fresh.
class AutopayState {
  const AutopayState({this.info, this.loading = false, this.error});
  final Autopay? info;
  final bool loading;
  final String? error;
}

final autopayProvider = NotifierProvider<AutopayStore, AutopayState>(AutopayStore.new);

class AutopayStore extends Notifier<AutopayState> {
  Api get _api => ref.read(apiProvider);
  String? get _token => ref.read(vaultProvider).read(TokenVault.customer);

  @override
  AutopayState build() {
    // a different customer (or none): forget the last one's autopay
    ref.watch(accountProvider.select((a) => a.signedIn));
    return const AutopayState();
  }

  Future<Autopay?> refresh() async {
    final t = _token;
    if (t == null) {
      state = const AutopayState();
      return null;
    }
    state = AutopayState(info: state.info, loading: true);
    try {
      final info = await _api.autopay(t);
      state = AutopayState(info: info);
      return info;
    } on ApiException catch (e) {
      state = AutopayState(info: state.info, error: e.message);
    } catch (_) {
      state = AutopayState(info: state.info, error: 'Could not load autopay. Pull down to try again.');
    }
    return state.info;
  }

  /// How long each subscription payment covers from the next one on. Throws [ApiException] (e.g. above the limit).
  Future<void> setPeriod(PackPeriod p) async {
    final t = _token;
    if (t == null) throw ApiException('Please sign in again.');
    state = AutopayState(info: await _api.setPackPeriod(t, p));
  }

  /// Try again after a pack could not be collected. Throws [ApiException] when it cannot.
  Future<void> retry() async {
    final t = _token;
    if (t == null) throw ApiException('Please sign in again.');
    state = AutopayState(info: await _api.retryAutopay(t));
  }

  /// Opens the UPI app (Easebuzz's page) to approve autopay and pay the first period. Throws [ApiException].
  Future<void> pay([int? subscriptionId]) async {
    final t = _token;
    if (t == null) throw ApiException('Please sign in again.');
    await openPayment(await _api.payAutopay(t, subscriptionId: subscriptionId));
  }
}

/// Opens the payment page in the UPI app / browser. Throws [ApiException] when it cannot.
Future<void> openPayment(String url) async {
  if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
    throw ApiException('Could not open the payment. Please try again.');
  }
}
