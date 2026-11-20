import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../product_info.dart';
import '../store/cart.dart';
import '../store/catalog.dart';
import '../theme.dart';
import '../widgets.dart';
import 'cart_screen.dart';
import 'subscribe_screen.dart';

/// One product: big swipeable photos, price, highlights, details, nutrition,
/// storage, then more from the same range and other things to try.
class ProductScreen extends ConsumerWidget {
  const ProductScreen({super.key, required this.product});
  final Product product;

  void _open(BuildContext context, Product p) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductScreen(product: p)));

  /// Another size of this product: the page switches in place (no new page to go back through).
  void _switch(BuildContext context, Product p) => Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(pageBuilder: (_, __, ___) => ProductScreen(product: p), transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    final info = infoFor(p);
    final all = ref.watch(catalogProvider.select((c) => c.products));
    final sameRange = [for (final o in all) if (o.sku != p.sku && o.category == p.category) o];
    // the same product in its other sizes and packs (Malai Paneer 200 g / 500 g / 1 kg; Dahi pouches and buckets), smallest first
    final sizes = sizesOf(p, all);
    // one or two from each other category, so the row shows the range rather than six ghees
    final seen = <String, int>{};
    final others = <Product>[];
    for (final o in all) {
      if (o.category == p.category) continue;
      final n = seen.update(o.category, (v) => v + 1, ifAbsent: () => 1);
      if (n <= 2) others.add(o);
      if (others.length >= 10) break;
    }

    return Scaffold(
      backgroundColor: Brand.page,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _Gallery(product: p)),
          SliverToBoxAdapter(child: _Header(product: p, sizes: sizes, onSize: (o) => _switch(context, o))),
          SliverToBoxAdapter(child: _Details(info: info)),
          if (sameRange.isNotEmpty) SliverToBoxAdapter(child: _Rail(title: 'More in ${p.category}', products: sameRange, onOpen: (o) => _open(context, o))),
          if (others.isNotEmpty) SliverToBoxAdapter(child: _Rail(title: 'You may also like', products: others, onOpen: (o) => _open(context, o))),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CartBar(),
          Container(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
            decoration: const BoxDecoration(
              color: Brand.page,
              boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -2))],
            ),
            child: !p.available
                // out of stock: nothing to buy or subscribe to
                ? Container(
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(border: Border.all(color: Brand.danger, width: 1.4), borderRadius: BorderRadius.circular(14)),
                    child: const OutOfStockLabel(size: 16),
                  )
                : Row(
                    children: [
                      Expanded(child: _SubscribeButton(product: p)),
                      const SizedBox(width: 10),
                      Expanded(child: LayoutBuilder(builder: (_, box) => AddButton(product: p, large: true, width: box.maxWidth))),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Gallery extends ConsumerStatefulWidget {
  const _Gallery({required this.product});
  final Product product;

  @override
  ConsumerState<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends ConsumerState<_Gallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final photos = p.gallery;
    final count = ref.watch(cartProvider.select((c) => c.count));
    final top = MediaQuery.paddingOf(context).top;
    Widget round(IconData icon, String tip, VoidCallback onTap, {int badge = 0}) => Material(
          color: Brand.page,
          shape: const CircleBorder(),
          elevation: 2,
          shadowColor: Colors.black26,
          child: IconButton(
            tooltip: tip,
            onPressed: onTap,
            icon: Badge(isLabelVisible: badge > 0, label: Text('$badge'), backgroundColor: Brand.accent, child: Icon(icon, color: Brand.ink, size: 22)),
          ),
        );

    return Container(
      // the page cream right up under the status bar (the photos' grey turns cream too), a hairline where the details start
      decoration: const BoxDecoration(color: Brand.page, border: Border(bottom: BorderSide(color: Brand.line))),
      padding: EdgeInsets.only(top: top),
      child: Stack(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: photos.isEmpty
                ? Hero(tag: 'p-${p.sku}', child: ProductImage(url: null, radius: 0, size: double.infinity))
                : PageView.builder(
                    itemCount: photos.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (_, i) {
                      final img = Padding(
                          padding: const EdgeInsets.fromLTRB(0, 56, 0, 0),
                          child: Stack(children: [
                            Positioned.fill(child: OutOfStockPhoto(available: p.available, big: true, child: ProductImage(url: photos[i], radius: 0, fit: BoxFit.contain))),
                            Positioned(top: 4, left: 0, child: OfferRibbon(product: p, big: true)),
                          ]));
                      return i == 0 ? Hero(tag: 'p-${p.sku}', child: img) : img;
                    },
                  ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: 8,
            child: Row(
              children: [
                round(Icons.arrow_back, 'Back', () => Navigator.of(context).maybePop()),
                const Spacer(),
                round(Icons.shopping_bag_outlined, 'Cart', () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CartScreen())), badge: count),
              ],
            ),
          ),
          if (p.offPercent > 0)
            Positioned(left: 16, bottom: 16, child: OffBadge(percent: p.offPercent)),
          if (photos.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 14,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < photos.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _page ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(color: i == _page ? Brand.accent : Brand.faint.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(3)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// how a product is packed, as it appears in its name; "Gaia Dahi Pouch" and "Gaia Dahi Cup" are one family
final _packing = RegExp(r'\b(tetra pack|ceka pack|cup|pouch|bucket|jar|tin|glass|box|tray|bottle|carton)\b', caseSensitive: false);

/// The product without its packing: "Gaia Dahi Pouch" / "Gaia Dahi Bucket" -> "gaia dahi".
String familyOf(String name) => name.toLowerCase().replaceAll(_packing, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

/// "Pouch", "Ceka Pack" ... from the name, or null when it does not say.
String? packingOf(String name) {
  final m = _packing.firstMatch(name);
  if (m == null) return null;
  return m.group(1)!.split(' ').map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase()).join(' ');
}

bool _isDahi(Product p) => p.category.toLowerCase().contains('dahi');

/// The Dahi cup stays out of Dahi's sizes (its 200 g would sit beside the pouch's 200 g); its own page shows none.
bool _dahiCup(Product p) => _isDahi(p) && packingOf(p.name) == 'Cup';

/// Every size and pack of [p]'s product (same family and category: Dahi pouches and buckets; Ghee jars,
/// Ceka pack and tin ...) when there is more than one, smallest first; else empty.
List<Product> sizesOf(Product p, List<Product> all) {
  if (_dahiCup(p)) return const [];
  final key = familyOf(p.name);
  final same = [for (final o in all) if (o.category == p.category && familyOf(o.name) == key && !_dahiCup(o)) o];
  if (same.length < 2) return const [];
  final at = {for (var i = 0; i < same.length; i++) same[i].sku: i};
  same.sort((a, b) {
    final x = packAmount(a.size), y = packAmount(b.size);
    if (x != null && y != null && x != y) return x.compareTo(y);
    if (x == null && y != null) return 1;
    if (x != null && y == null) return -1;
    return at[a.sku]!.compareTo(at[b.sku]!); // as the list orders them
  });
  return same;
}

/// The chip for [o] among [sizes]: its size, plus how it is packed when the family mixes packs ("1 Ltr Jar",
/// "1 Ltr Ceka Pack"). Dahi shows only the size, pouch or bucket alike: 200 g, 400 g, 1 kg, 5 kg, 15 kg.
String sizeLabel(Product o, List<Product> sizes) {
  final packs = {for (final s in sizes) packingOf(s.name)};
  final size = o.size?.isNotEmpty == true ? o.size! : null;
  final pack = packs.length > 1 && !_isDahi(o) ? packingOf(o.name) : null;
  if (size == null) return pack ?? o.name;
  return pack == null ? size : '$size $pack';
}

/// "200 g" -> 200, "1 kg" -> 1000, "1 Ltr" -> 1000, "6 x 80 g" -> 480 (grams or millilitres); null when unclear.
double? packAmount(String? size) {
  if (size == null) return null;
  final t = size.toLowerCase().replaceAll(',', '.');
  final m = RegExp(r'(?:(\d+)\s*[x×]\s*)?(\d+(?:\.\d+)?)\s*(kg|kgs|g|gm|gms|gram|grams|grm|grms|l|ltr|ltrs|litre|litres|liter|ml)\b').firstMatch(t);
  if (m == null) return null;
  final count = m.group(1) == null ? 1 : double.parse(m.group(1)!);
  final n = double.parse(m.group(2)!);
  final unit = m.group(3)!;
  final big = unit.startsWith('k') || unit == 'l' || unit.startsWith('lt') || unit.startsWith('li');
  return count * n * (big ? 1000 : 1);
}

class _Header extends StatelessWidget {
  const _Header({required this.product, this.sizes = const [], this.onSize});
  final Product product;

  /// All packs of this product (this one included); empty when it comes in one size.
  final List<Product> sizes;
  final void Function(Product)? onSize;

  @override
  Widget build(BuildContext context) {
    final p = product;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Brand.accentTint, borderRadius: BorderRadius.circular(6)),
                child: Text(p.category, style: const TextStyle(color: Brand.accent, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // the website's Kamal title
          Text(p.name, style: const TextStyle(fontFamily: displayFont, fontSize: 30, height: 1.15, color: Brand.accent)),
          if (sizes.length > 1) ...[
            const SizedBox(height: 12),
            // the other packs: tap one and the page shows it
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final o in sizes)
                ChoiceChip(
                  label: Text(sizeLabel(o, sizes)),
                  selected: o.sku == p.sku,
                  showCheckmark: false,
                  backgroundColor: Brand.page,
                  selectedColor: Brand.accent,
                  side: BorderSide(color: o.sku == p.sku ? Brand.accent : Brand.line, width: 1.4),
                  labelStyle: TextStyle(
                    fontFamily: appFont,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: o.sku == p.sku ? Colors.white : (o.available ? Brand.accent : Brand.faint),
                    // an out-of-stock size is struck through (it can still be opened)
                    decoration: o.available ? null : TextDecoration.lineThrough,
                  ),
                  onSelected: (_) {
                    if (o.sku != p.sku) onSize?.call(o);
                  },
                ),
            ]),
          ] else if (p.size != null && p.size!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(p.size!, style: const TextStyle(fontSize: 14, color: Brand.muted, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(child: PriceTag(product: p, size: 28)),
              if (p.offPercent > 0) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: Brand.sky, borderRadius: BorderRadius.circular(6)),
                  child: Text('${p.offPercent}% Off', style: const TextStyle(color: Brand.accent, fontSize: 14, fontWeight: FontWeight.w500)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(p.offPercent > 0 ? 'MRP ${rupees(p.mrp)} · Inclusive of all taxes' : 'Inclusive of all taxes', style: const TextStyle(fontSize: 12, color: Brand.faint)),
        ],
      ),
    );
  }
}

/// Just the short description for now: two lines, tap for the rest.
class _Details extends StatefulWidget {
  const _Details({required this.info});
  final ProductInfo info;

  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  bool _more = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: GestureDetector(
        onTap: () => setState(() => _more = !_more),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: widget.info.about),
            if (!_more) const TextSpan(text: '  Read more', style: TextStyle(color: Brand.accent, fontWeight: FontWeight.w700)),
          ]),
          maxLines: _more ? null : 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, color: Brand.muted, height: 1.45),
        ),
      ),
    );
  }
}

/// Same size, shape and text as the Add to cart button beside it; outlined instead of filled.
class _SubscribeButton extends StatelessWidget {
  const _SubscribeButton({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 50,
        child: OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SubscribeScreen(product: product))),
          style: OutlinedButton.styleFrom(
            foregroundColor: Brand.accent,
            minimumSize: const Size(0, 50),
            padding: EdgeInsets.zero,
            side: const BorderSide(color: Brand.accent, width: 1.4),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontFamily: appFont, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.1),
          ),
          icon: const Icon(Icons.event_repeat_rounded, size: 20),
          label: const Text('Subscribe'),
        ),
      );
}

/// A sideways row of product tiles.
class _Rail extends StatelessWidget {
  const _Rail({required this.title, required this.products, required this.onOpen});
  final String title;
  final List<Product> products;
  final void Function(Product) onOpen;

  static const _w = 158.0;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(title, style: const TextStyle(fontFamily: displayFont, fontSize: 23, color: Brand.accent))),
          const SizedBox(height: 12),
          SizedBox(
            height: SiteProductCard.heightFor(_w),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: products.length,
              separatorBuilder: (_, __) => const SizedBox(width: 14),
              itemBuilder: (_, i) => SiteProductCard(product: products[i], width: _w, onOpen: () => onOpen(products[i])),
            ),
          ),
        ],
      ),
    );
  }
}
