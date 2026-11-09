import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'screens/cart_screen.dart';
import 'store/cart.dart';
import 'store/catalog.dart';
import 'store/quote.dart';

/// Takes an offer in one tap (its banner on the home screen): the offer's product goes into the cart in the
/// quantity the offer needs - topping up what is already there, nothing else touched - its code is applied,
/// and the cart opens with the offer on. A whole-order offer only applies its code.
Future<void> claimOffer(BuildContext context, WidgetRef ref, Offer o) async {
  final catalog = ref.read(catalogProvider);
  if (o.code != null) ref.read(couponProvider.notifier).apply(o.code!);
  if (o.appliesTo != 'cart') {
    Product? p;
    for (final x in catalog.productsOf(o)) {
      if (x.available) {
        p = x;
        break;
      }
    }
    if (p == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This offer\'s products are out of stock right now.')));
      return;
    }
    // enough to qualify: the "buy N" of a free-item offer, the minimum quantity, the minimum amount
    var n = 1;
    if (o.isFree && o.buyQty != null) n = o.buyQty!;
    if (o.minQty > n) n = o.minQty;
    if (o.minAmount > 0 && p.price > 0 && (o.minAmount / p.price).ceil() > n) n = (o.minAmount / p.price).ceil();
    ref.read(cartProvider.notifier).ensureQty(p, n);
  }
  if (context.mounted) await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CartScreen()));
}
