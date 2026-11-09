import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../store/cart.dart';
import '../store/catalog.dart';
import '../store/quote.dart';
import '../theme.dart';
import '../widgets.dart';
import 'cart_screen.dart';
import 'product_screen.dart';

/// One offer: what it gives, its conditions, its code, and the products it is on (add them right here).
class OfferScreen extends ConsumerWidget {
  const OfferScreen({super.key, required this.offerId});
  final int offerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final o = catalog.offerById(offerId);
    if (o == null) {
      return Scaffold(
        backgroundColor: Brand.page,
        appBar: AppBar(title: const Text('Offer')),
        body: const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('This offer has ended.', style: TextStyle(fontSize: 16, color: Brand.muted)))),
      );
    }
    final products = catalog.productsOf(o);
    final gift = o.freeSku == null ? null : catalog.bySku(o.freeSku!);
    final width = MediaQuery.sizeOf(context).width;
    final cols = width >= 900 ? 4 : width >= 600 ? 3 : 2;
    final tileW = (width - 32 - (cols - 1) * 10) / cols;

    return Scaffold(
      backgroundColor: Brand.page,
      appBar: AppBar(title: const Text('Offer')),
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: OfferHero(offer: o, gift: gift))),
        if (o.appliesTo == 'cart' ? o.code != null : products.any((p) => p.available))
          SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 0), child: ClaimOfferButton(offer: o))),
        if (o.appliesTo == 'cart')
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: Text(
                o.code != null ? 'Add anything to your cart and apply ${o.code} at checkout.' : 'Applies to your whole order - add anything you like.',
                style: const TextStyle(fontSize: 15, color: Brand.title, fontWeight: FontWeight.w600),
              ),
            ),
          )
        else ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 12),
              child: Text('${products.length} ${products.length == 1 ? 'product' : 'products'} on this offer',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Brand.title)),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisSpacing: 12,
                crossAxisSpacing: 10,
                mainAxisExtent: ProductTile.heightFor(tileW),
              ),
              delegate: SliverChildBuilderDelegate(
                (_, i) => ProductTile(
                  product: products[i],
                  onOpen: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductScreen(product: products[i]))),
                ),
                childCount: products.length,
              ),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ]),
      bottomNavigationBar: const SafeArea(top: false, child: CartBar()),
    );
  }
}

/// The offer's headline card: badge, title, what it gives, conditions and the code to copy.
class OfferHero extends ConsumerWidget {
  const OfferHero({super.key, required this.offer, this.gift});
  final Offer offer;
  final Product? gift;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = offer;
    final applied = ref.watch(couponProvider) == o.code && o.code != null;
    final terms = <String>[
      if (o.minAmount > 0) 'On orders of ${rupees(o.minAmount)} or more${o.appliesTo == 'cart' ? '' : ' of these items'}',
      if (o.minQty > 0) 'Buy at least ${o.minQty}',
      if (o.kind == 'percent' && o.maxDiscount != null) 'Up to ${rupees(o.maxDiscount!)} off',
      if (o.firstOrderOnly) 'For your first order',
      if (o.endsAt != null) 'Ends ${_day(o.endsAt!)}',
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(colors: [Brand.accent, Brand.accentDark], begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: Brand.lift,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: Brand.veg, borderRadius: BorderRadius.circular(6)),
            child: Text(o.tag, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 0.6)),
          ),
          const Spacer(),
          Icon(o.isFree ? Icons.card_giftcard_rounded : Icons.local_offer_rounded, color: Colors.white.withValues(alpha: 0.35), size: 30),
        ]),
        const SizedBox(height: 12),
        Text(o.title, style: const TextStyle(color: Colors.white, fontSize: 23, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
        if ((o.description ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(o.description!, style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13.5, height: 1.35)),
        ],
        if (gift != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              ProductImage(url: gift!.image, size: 46, radius: 10, fit: BoxFit.contain),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('FREE: ${o.freeQty ?? 1} x ${gift!.name}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                  if ((gift!.size ?? '').isNotEmpty) Text(gift!.size!, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5)),
                ]),
              ),
              Text(rupees(gift!.price), style: TextStyle(color: Colors.white.withValues(alpha: 0.7), decoration: TextDecoration.lineThrough, decorationColor: Colors.white70)),
            ]),
          ),
        ],
        if (terms.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in terms)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(border: Border.all(color: Colors.white.withValues(alpha: 0.35)), borderRadius: BorderRadius.circular(20)),
                child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
          ]),
        ],
        if (o.code != null) ...[
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: o.code!));
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Code ${o.code} copied')));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white54)),
                  child: Row(children: [
                    Text(o.code!, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 2)),
                    const Spacer(),
                    const Icon(Icons.copy_rounded, color: Colors.white70, size: 18),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: applied ? null : () => ref.read(couponProvider.notifier).apply(o.code!),
              style: FilledButton.styleFrom(backgroundColor: Brand.page, foregroundColor: Brand.accent, disabledBackgroundColor: Colors.white24, disabledForegroundColor: Colors.white, minimumSize: const Size(96, 46)),
              child: Text(applied ? 'Applied' : 'Apply'),
            ),
          ]),
        ],
      ]),
    );
  }

  static String _day(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]}';
  }
}

/// "Offers for you" on the home page: a sideways row of offer cards; each opens its offer.
class OffersStrip extends ConsumerWidget {
  const OffersStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offers = ref.watch(catalogProvider.select((c) => c.offers));
    if (offers.isEmpty) return const SizedBox.shrink();
    final w = (MediaQuery.sizeOf(context).width * 0.72).clamp(240.0, 340.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 26, 20, 12),
        child: Row(children: [
          Icon(Icons.local_offer_rounded, color: Brand.veg, size: 22),
          SizedBox(width: 8),
          Text('Offers for you', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Brand.title, letterSpacing: -0.3)),
        ]),
      ),
      SizedBox(
        height: 128,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: offers.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => _OfferCard(offer: offers[i], width: w),
        ),
      ),
    ]);
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, required this.width});
  final Offer offer;
  final double width;

  @override
  Widget build(BuildContext context) {
    final o = offer;
    return SizedBox(
      width: width,
      child: Material(
        color: Brand.accent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OfferScreen(offerId: o.id))),
          child: Stack(children: [
            Positioned(
              right: -18,
              bottom: -22,
              child: Icon(o.isFree ? Icons.card_giftcard_rounded : Icons.local_offer_rounded, size: 110, color: Colors.white.withValues(alpha: 0.08)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: Brand.veg, borderRadius: BorderRadius.circular(5)),
                  child: Text(o.tag, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Text(o.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.2, fontWeight: FontWeight.w700)),
                ),
                Row(children: [
                  if (o.code != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(border: Border.all(color: Colors.white54), borderRadius: BorderRadius.circular(5)),
                      child: Text('USE ${o.code}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
                    ),
                  const Spacer(),
                  const Text('View', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Takes an offer in one tap: its product goes into the cart in the quantity the offer needs (topping up
/// what is already there, nothing else touched), its code is applied, and the cart opens with the offer on.
/// A whole-order offer only applies its code. Returns false when there is nothing on sale to add.
Future<bool> claimOffer(BuildContext context, WidgetRef ref, Offer o) async {
  final catalog = ref.read(catalogProvider);
  final cart = ref.read(cartProvider.notifier);
  if (o.code != null) ref.read(couponProvider.notifier).apply(o.code!);
  if (o.appliesTo != 'cart') {
    final p = catalog.productsOf(o).where((x) => x.available).firstOrNull;
    if (p == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The products on this offer are out of stock right now.')));
      return false;
    }
    // enough to qualify: the "buy N" of a free-item offer, the minimum quantity, the minimum amount
    var n = 1;
    if (o.isFree && o.buyQty != null) n = o.buyQty!;
    if (o.minQty > n) n = o.minQty;
    if (o.minAmount > 0 && p.price > 0) {
      final byAmount = (o.minAmount / p.price).ceil();
      if (byAmount > n) n = byAmount;
    }
    cart.ensureQty(p, n);
  }
  if (context.mounted) openCart(context);
  return true;
}

/// The big "Add to cart with offer" button under an offer.
class ClaimOfferButton extends ConsumerWidget {
  const ClaimOfferButton({super.key, required this.offer});
  final Offer offer;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FilledButton.icon(
        onPressed: () => claimOffer(context, ref, offer),
        style: FilledButton.styleFrom(backgroundColor: Brand.veg, minimumSize: const Size.fromHeight(52), textStyle: const TextStyle(fontFamily: appFont, fontSize: 16, fontWeight: FontWeight.w800)),
        icon: Icon(offer.appliesTo == 'cart' ? Icons.check_circle_outline_rounded : Icons.add_shopping_cart_rounded),
        label: Text(offer.appliesTo == 'cart' ? (offer.code != null ? 'Apply ${offer.code} to my cart' : 'Shop now') : 'Add to cart with offer'),
      );
}

/// The offers on a product, on its page: each as a green card; tap adds it with the offer on.
class ProductOffers extends ConsumerWidget {
  const ProductOffers({super.key, required this.product});
  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!product.available) return const SizedBox.shrink();
    final offers = ref.watch(catalogProvider.select((c) => c.offersFor(product)));
    if (offers.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(children: [
        for (final o in offers)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: const Color(0xFFE6F4EA),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFB7DFC3))),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OfferScreen(offerId: o.id))),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Row(children: [
                    Icon(o.isFree ? Icons.card_giftcard_rounded : Icons.local_offer_rounded, color: Brand.veg, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(o.title, style: const TextStyle(color: Brand.veg, fontWeight: FontWeight.w800, fontSize: 14.5)),
                        if (o.code != null) Text('Use code ${o.code}', style: const TextStyle(color: Brand.veg, fontSize: 12.5)),
                      ]),
                    ),
                    TextButton(onPressed: () => claimOffer(context, ref, o), child: const Text('Add', style: TextStyle(color: Brand.veg, fontWeight: FontWeight.w900))),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Opens the cart (used by the offer page's bar).
void openCart(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CartScreen()));
