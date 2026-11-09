import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import 'account.dart';
import 'cart.dart';
import 'core.dart';

/// The coupon code the customer applied at the cart / checkout (null: none). Not kept across restarts.
final couponProvider = NotifierProvider<CouponStore, String?>(CouponStore.new);

class CouponStore extends Notifier<String?> {
  @override
  String? build() => null;

  void apply(String code) {
    final c = code.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    state = c.isEmpty ? null : c;
  }

  void remove() => state = null;
}

/// The cart priced by the server with every offer that applies (see Dashboard: Marketing > Offers).
/// Fetched again whenever the cart or the coupon changes; null when the cart is empty or the server
/// could not be reached - the screens then fall back to the cart's own prices.
final quoteProvider = AsyncNotifierProvider<QuoteStore, CartQuote?>(QuoteStore.new);

class QuoteStore extends AsyncNotifier<CartQuote?> {
  @override
  Future<CartQuote?> build() async {
    final cart = ref.watch(cartProvider);
    final code = ref.watch(couponProvider);
    if (cart.isEmpty) return null;
    // a short pause, so tapping + five times asks the server once; a newer cart replaces this one
    await Future<void>.delayed(const Duration(milliseconds: 250));
    try {
      final token = ref.read(accountProvider.notifier).token;
      return await ref.read(apiProvider).quote(cart.lines, code: code, token: token);
    } catch (_) {
      return null;
    }
  }
}

/// The latest quote (while a changed cart is being priced, the previous one stays on screen), or null.
CartQuote? currentQuote(WidgetRef ref) {
  if (ref.watch(cartProvider.select((c) => c.isEmpty))) return null;
  return ref.watch(quoteProvider).value;
}
