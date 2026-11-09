import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'models.dart';
import 'screens/cart_screen.dart';
import 'screens/subscribe_screen.dart';
import 'store/cart.dart';
import 'store/catalog.dart';
import 'store/quote.dart';
import 'theme.dart';

/// Turns the website photos' grey backdrop (233, 233, 233) into the page's cream (247, 245, 232).
const _greyToCream = <double>[
  247 / 233, 0, 0, 0, 0, //
  0, 245 / 233, 0, 0, 0, //
  0, 0, 232 / 233, 0, 0, //
  0, 0, 0, 1, 0,
];

/// A product photo, or a soft placeholder when there isn't one (or it can't load).
class ProductImage extends StatelessWidget {
  const ProductImage({super.key, required this.url, this.size, this.radius = 16, this.circle = false, this.fit = BoxFit.cover, this.outlined = false, this.transparent = false, this.cream = true});

  /// No backdrop at all (the website's category icons sit straight on the page).
  final bool transparent;

  /// The photo's grey backdrop (the website's pack shots) turned into the page's cream - everywhere by default.
  final bool cream;

  final String? url;
  final double? size;
  final double radius;
  final bool circle;
  final BoxFit fit;

  /// A hairline round a small thumbnail, so a white pack shot still reads as a picture on a white page.
  final bool outlined;

  Widget _placeholder() => Container(
        // white, like the pack shots themselves
        decoration: const BoxDecoration(
          color: Brand.page,
        ),
        alignment: Alignment.center,
        // the logo stays small whatever the box: half a small box, at most 110 px wide
        child: Opacity(
          opacity: 0.35,
          child: Image.asset('assets/images/gaia-logo.png', width: (size == null || !size!.isFinite) ? 110 : (size! * 0.5).clamp(16, 110).toDouble(), fit: BoxFit.contain),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final u = url;
    final Widget img = u == null || u.isEmpty
        ? _placeholder()
        : u.startsWith('asset:')
            // the website's photos and icons, shipped in the app
            ? (u.endsWith('.svg')
                ? SvgPicture.asset(u.substring(6), fit: fit == BoxFit.cover ? BoxFit.contain : fit)
                // a website photo fills its box: its own grey runs into the box's
                : Image.asset(u.substring(6), fit: BoxFit.cover, cacheWidth: 800, errorBuilder: (_, __, ___) => _placeholder()))
            : LayoutBuilder(builder: (context, box) {
            // decode at the size it is shown (rounded up to steps of 200 px so the same photo in a
            // tile and a rail shares one decoded copy) instead of the full-resolution original
            final w = (box.maxWidth.isFinite ? box.maxWidth : (size ?? 400)) * MediaQuery.devicePixelRatioOf(context);
            final px = ((w / 200).ceil() * 200).clamp(200, 1600);
            return CachedNetworkImage(
              imageUrl: url!,
              fit: fit,
              memCacheWidth: px,
              fadeInDuration: const Duration(milliseconds: 150),
              // the photo grey, which the cream filter turns into the page colour
              placeholder: (_, __) => Container(color: Brand.photo),
              errorWidget: (_, __, ___) => _placeholder(),
            );
          });
    // a pack shot, from the Dashboard or shipped in the app (not an icon)
    final photo = u != null && u.isNotEmpty && !u.split('?').first.endsWith('.svg');
    final onCream = cream && photo;
    final sized = SizedBox(
      width: size,
      height: size,
      child: transparent
          ? img
          : ColoredBox(
              color: photo && !onCream ? Brand.photo : Brand.page,
              // on Home the photo's grey becomes the cream, channel by channel
              child: onCream ? ColorFiltered(colorFilter: const ColorFilter.matrix(_greyToCream), child: img) : img,
            ),
    );
    if (circle) return ClipOval(child: sized);
    final clipped = ClipRRect(borderRadius: BorderRadius.circular(radius), child: sized);
    if (!outlined) return clipped;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(border: Border.all(color: Brand.line), borderRadius: BorderRadius.circular(radius)),
      child: clipped,
    );
  }
}

/// The green offer ribbon on a product's photo (Dashboard: Marketing > Offers): the best offer's badge,
/// with "+1" when more than one applies. Nothing when no offer covers it or it is out of stock.
class OfferRibbon extends ConsumerWidget {
  const OfferRibbon({super.key, required this.product, this.big = false});
  final Product product;
  final bool big;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!product.available) return const SizedBox.shrink();
    final offers = ref.watch(catalogProvider.select((c) => c.offersFor(product)));
    if (offers.isEmpty) return const SizedBox.shrink();
    final more = offers.length - 1;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: big ? 9 : 7, vertical: big ? 4 : 3),
      decoration: const BoxDecoration(
        color: Brand.veg,
        borderRadius: BorderRadius.only(topRight: Radius.circular(8), bottomRight: Radius.circular(8)),
        boxShadow: [BoxShadow(color: Color(0x26000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(offers.first.isFree ? Icons.card_giftcard_rounded : Icons.local_offer_rounded, size: big ? 13 : 11, color: Colors.white),
        SizedBox(width: big ? 5 : 4),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: big ? 150 : 110),
          child: Text(offers.first.tag,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: appFont, color: Colors.white, fontSize: big ? 11.5 : 10, fontWeight: FontWeight.w800, letterSpacing: 0.4, height: 1.1)),
        ),
        if (more > 0) Text(' +$more', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: big ? 11 : 9.5, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

/// An out-of-stock product's photo: grey and faded, with a red diagonal OUT OF STOCK band across it.
class OutOfStockPhoto extends StatelessWidget {
  const OutOfStockPhoto({super.key, required this.available, required this.child, this.big = false});
  final bool available;
  final Widget child;

  /// The product page's large photo: a bigger band.
  final bool big;

  static const _grey = <double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0,
  ];

  @override
  Widget build(BuildContext context) {
    if (available) return child;
    return ClipRect(
      child: Stack(fit: StackFit.passthrough, children: [
        Opacity(opacity: 0.45, child: ColorFiltered(colorFilter: const ColorFilter.matrix(_grey), child: child)),
        Positioned.fill(
          child: Center(
            child: Transform.rotate(
              angle: -0.5,
              child: OverflowBox(
                maxWidth: double.infinity,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: big ? 80 : 40, vertical: big ? 10 : 5),
                  decoration: BoxDecoration(color: Brand.danger, boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))]),
                  child: Text('OUT OF STOCK',
                      style: TextStyle(fontFamily: appFont, color: Colors.white, fontWeight: FontWeight.w800, fontSize: big ? 22 : 12.5, letterSpacing: 1.2, height: 1.1)),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// The red "Out of stock" words in place of Add to cart / Subscribe.
class OutOfStockLabel extends StatelessWidget {
  const OutOfStockLabel({super.key, this.size = 14.5});
  final double size;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.remove_shopping_cart_outlined, size: size + 2, color: Brand.danger),
        const SizedBox(width: 6),
        Text('Out of stock', style: TextStyle(fontFamily: appFont, fontSize: size, fontWeight: FontWeight.w800, color: Brand.danger)),
      ]);
}

/// The first item in the cart brings up the View cart bar, which takes the bottom of the screen: once it is
/// there, the product just tapped is scrolled (only if it would be hidden, and only as far as needed) to sit
/// just above the bar, so the customer never has to scroll back to it.
void keepInView(BuildContext context) {
  // two frames: the button turns into the - 1 + stepper and the bar appears, then both are laid out
  WidgetsBinding.instance.addPostFrameCallback((_) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
    WidgetsBinding.instance.scheduleFrame();
  });
}

/// Add to cart, which becomes a  -  1  +  stepper once the item is in the cart.
/// [large] is the product page's solid "Add to cart".
class AddButton extends ConsumerWidget {
  const AddButton({super.key, required this.product, this.large = false, this.width});

  final Product product;
  final bool large;
  final double? width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!product.available) {
      return SizedBox(width: width, height: large ? 50 : 40, child: Align(alignment: large ? Alignment.center : Alignment.centerLeft, child: OutOfStockLabel(size: large ? 16 : 14.5)));
    }
    // only this product's quantity: the button rebuilds when it changes, not for every cart change
    final qty = ref.watch(cartProvider.select((c) => c.qtyOf(product.sku)));
    final cart = ref.read(cartProvider.notifier);
    final w = width ?? (large ? 160.0 : (qty == 0 ? 130.0 : 84.0));
    final h = large ? 50.0 : 40.0;
    final r = BorderRadius.circular(large ? 14 : 9);

    if (qty == 0) {
      if (large) {
        return SizedBox(
          width: w,
          height: h,
          child: FilledButton.icon(
            onPressed: () {
              HapticFeedback.lightImpact();
              cart.add(product);
              keepInView(context);
            },
            style: FilledButton.styleFrom(minimumSize: Size(w, h), shape: RoundedRectangleBorder(borderRadius: r), padding: EdgeInsets.zero),
            icon: const Icon(Icons.add_shopping_cart, size: 20),
            label: const Text('Add to cart'),
          ),
        );
      }
      return AddToCartPill(
        width: w,
        onTap: () {
          HapticFeedback.lightImpact();
          cart.add(product);
          keepInView(context);
        },
      );
    }
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: Brand.accent,
        borderRadius: r,
        boxShadow: [BoxShadow(color: Brand.accent.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _step(Icons.remove, () => cart.setQty(product.sku, qty - 1), 'Remove one'),
          Flexible(
            child: InkWell(
              child: Text('$qty', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: large ? 18 : 15)),
            ),
          ),
          _step(Icons.add, () => cart.add(product), 'Add one more'),
        ],
      ),
    );
  }

  Widget _step(IconData icon, VoidCallback onTap, String label) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Semantics(
          button: true,
          label: label,
          child: SizedBox(width: large ? 48 : 26, height: double.infinity, child: Icon(icon, color: Colors.white, size: large ? 22 : 16)),
        ),
      );
}

/// The plain Add to cart button (no box); its icon and text are exactly the Subscribe link's (size, weight, colour).
class AddToCartPill extends StatelessWidget {
  const AddToCartPill({super.key, required this.onTap, required this.width});
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    // a text link, the same as Subscribe: icon and navy words, no box
    final r = BorderRadius.circular(8);
    return InkWell(
      onTap: onTap,
      borderRadius: r,
      child: Container(
        width: width,
        height: 40,
        alignment: Alignment.centerLeft,
        child: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.add_shopping_cart_rounded, size: 17, color: Brand.accent),
            SizedBox(width: 6),
            Text('Add to Cart', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Brand.accent)),
            Icon(Icons.chevron_right_rounded, size: 18, color: Brand.accent),
          ]),
        ),
      ),
    );
  }
}

/// The Subscribe link, as it always was.
class SubscribeLink extends StatelessWidget {
  const SubscribeLink({super.key, required this.product, this.chevron = false});
  final Product product;
  final bool chevron;

  @override
  Widget build(BuildContext context) => !product.available ? const SizedBox.shrink() : InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SubscribeScreen(product: product))),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.event_repeat_rounded, size: 17, color: Brand.accent),
            const SizedBox(width: 6),
            const Text('Subscribe', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Brand.accent)),
            if (chevron) const Icon(Icons.chevron_right_rounded, size: 18, color: Brand.accent),
          ]),
        ),
      );
}

/// Selling price, with the MRP struck through and the saving when there is one.
class PriceTag extends StatelessWidget {
  const PriceTag({super.key, required this.product, this.size = 16});
  final Product product;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = product;
    // one line always: the struck-out MRP gives way before the price ever wraps
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(rupees(p.price),
            style: TextStyle(
                fontSize: size, fontWeight: FontWeight.w800, color: p.available ? Brand.ink : Brand.faint, height: 1.1, decoration: p.available ? null : TextDecoration.lineThrough)),
        if (p.offPercent > 0 && p.available) ...[
          const SizedBox(width: 6),
          Flexible(
            child: Text(rupees(p.mrp),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: size * 0.72, color: Brand.faint, decoration: TextDecoration.lineThrough, height: 1.3)),
          ),
        ],
      ],
    );
  }
}

/// "12% OFF" ribbon for the corner of a product photo.
class OffBadge extends StatelessWidget {
  const OffBadge({super.key, required this.percent});
  final int percent;

  @override
  Widget build(BuildContext context) => Container(
        // the website's light-blue tag
        margin: const EdgeInsets.all(8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: Brand.sky, borderRadius: BorderRadius.circular(6)),
        child: Text('$percent% Off', style: const TextStyle(color: Brand.accent, fontSize: 13, fontWeight: FontWeight.w500)),
      );
}

/// A compact product tile: photo with Add to cart on its corner, then name, size and price.
/// Used in the menu grid and the "you may also like" rows.
class ProductTile extends ConsumerWidget {
  const ProductTile({super.key, required this.product, required this.onOpen, this.addBelow = false});

  /// The height a tile [width] wide needs: its photo plus room for size, two lines of name, price and Subscribe.
  static double heightFor(double width, {bool addBelow = false}) => (width - 12) / 1.08 + 150 + (addBelow ? 34 : 0);
  final Product product;
  final VoidCallback onOpen;

  /// Add to cart goes under the price instead of on the photo's corner.
  final bool addBelow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    return Material(
      color: Brand.page,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Brand.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1.08,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      // the website's photo fills the box (its grey is the box's); others sit on white with room
                      child: Container(
                        decoration: BoxDecoration(color: Brand.page, borderRadius: BorderRadius.circular(14)),
                        clipBehavior: Clip.antiAlias,
                        padding: (p.image ?? '').startsWith('asset:') ? EdgeInsets.zero : const EdgeInsets.fromLTRB(10, 10, 10, 18),
                        child: Hero(tag: 'p-${p.sku}', child: OutOfStockPhoto(available: p.available, child: ProductImage(url: p.image, radius: 0, fit: BoxFit.contain))),
                      ),
                    ),
                    if (p.offPercent > 0) Positioned(top: 0, left: 0, child: OffBadge(percent: p.offPercent)),
                    Positioned(top: p.offPercent > 0 ? 28 : 6, left: -6, child: OfferRibbon(product: p)),
                    // ADD sits on the photo's corner so it is always in the same place
                    if (!addBelow) Positioned(right: 6, bottom: -14, child: AddButton(product: p)),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(6, addBelow ? 8 : 20, 6, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // the name, then its quantity (500 ml, 1 Ltr) under it
                  SizedBox(
                    height: 36,
                    // two lines normally; with large phone text only whole lines, never half of one
                    child: Text(p.name,
                        maxLines: (36 / MediaQuery.textScalerOf(context).scale(13.5 * 1.3)).floor().clamp(1, 2),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.3, color: Brand.ink)),
                  ),
                  SizedBox(
                    height: 18,
                    child: (p.size != null && p.size!.isNotEmpty)
                        ? Text(p.size!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Brand.muted, fontWeight: FontWeight.w600))
                        : null,
                  ),
                  const SizedBox(height: 6),
                  PriceTag(product: p),
                  if (addBelow) ...[
                    const SizedBox(height: 4),
                    AddButton(product: p),
                  ],
                  const SizedBox(height: 6),
                  // every product can be subscribed to, right from the list
                  SubscribeLink(product: p, chevron: true),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The website's product card: the photo on its grey rounded tile (an offer tag on its corner), then on the
/// page itself - no card around it - the name, size, price, Subscribe, and a full-width navy Add to Cart.
class SiteProductCard extends StatelessWidget {
  const SiteProductCard({super.key, required this.product, required this.onOpen, required this.width, this.cream = true});
  final Product product;
  final VoidCallback onOpen;
  final double width;

  /// The photo's grey backdrop turned cream, as in the Home rows (the product page's rails).
  final bool cream;

  /// Its height at [width]: the square photo plus room for two lines of name, size, price, Subscribe and the button.
  static double heightFor(double width) => width + 188;

  @override
  Widget build(BuildContext context) {
    final p = product;
    return SizedBox(
      width: width,
      child: GestureDetector(
        onTap: onOpen,
        behavior: HitTestBehavior.opaque,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(children: [
              Positioned.fill(child: Hero(tag: 'p-${p.sku}', child: OutOfStockPhoto(available: p.available, child: ProductImage(url: p.image, radius: 14, fit: BoxFit.contain, cream: cream)))),
              if (p.offPercent > 0)
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: Brand.sky, borderRadius: BorderRadius.circular(6)),
                    child: Text('${p.offPercent}% Off', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Brand.accent)),
                  ),
                ),
              Positioned(top: p.offPercent > 0 ? 38 : 10, left: 0, child: OfferRibbon(product: p, big: true)),
            ]),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 46,
            child: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.3, color: Brand.title)),
          ),
          SizedBox(
            height: 21,
            child: Text(p.size ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, color: Brand.muted, fontWeight: FontWeight.w500)),
          ),
          const SizedBox(height: 2),
          SizedBox(height: 28, child: PriceTag(product: p, size: 19)),
          SizedBox(height: 31, child: Align(alignment: Alignment.centerLeft, child: SubscribeLink(product: p))),
          const SizedBox(height: 6),
          AddButton(product: p, width: width),
        ]),
      ),
    );
  }
}

/// A wide product card for the home page's sideways rows: photo on the left; name, size, price,
/// Subscribe and Add to cart on the right.
class ProductRowCard extends StatelessWidget {
  const ProductRowCard({super.key, required this.product, required this.onOpen, this.width = 300});

  static const double height = 192;
  final Product product;
  final VoidCallback onOpen;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = product;
    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: Brand.page,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Brand.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Row(children: [
            SizedBox(
              width: width * 0.4,
              child: Stack(children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Hero(tag: 'p-${p.sku}', child: OutOfStockPhoto(available: p.available, child: ProductImage(url: p.image, radius: 12, fit: BoxFit.contain, cream: true))),
                  ),
                ),
                if (p.offPercent > 0) Positioned(top: 0, left: 0, child: OffBadge(percent: p.offPercent)),
                Positioned(top: p.offPercent > 0 ? 30 : 8, left: 0, child: OfferRibbon(product: p)),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 12, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.25, color: Brand.ink)),
                  if (p.size != null && p.size!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(p.size!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Brand.muted, fontWeight: FontWeight.w600)),
                    ),
                  const Spacer(),
                  PriceTag(product: p, size: 18),
                  const SizedBox(height: 2),
                  SubscribeLink(product: p, chevron: true),
                  const SizedBox(height: 2),
                  // the button takes the text column's whole width
                  LayoutBuilder(builder: (_, box) => AddButton(product: p, width: box.maxWidth)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The red bar at the bottom once something is in the cart.
class CartBar extends ConsumerWidget {
  const CartBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    if (cart.count == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Material(
        color: Brand.accent,
        borderRadius: BorderRadius.circular(16),
        elevation: 6,
        shadowColor: Brand.accent.withValues(alpha: 0.5),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CartScreen())),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${cart.count} ${cart.count == 1 ? 'ITEM' : 'ITEMS'}',
                          style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                      Text(rupees(cart.subtotal),
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                const Text('View cart', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                const Icon(Icons.chevron_right, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Bill details" box, shared by the cart and checkout.
class BillDetails extends ConsumerWidget {
  const BillDetails({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    // the server's prices with every offer; the cart's own figures until it answers (or if it can't)
    final q = currentQuote(ref);
    final subtotal = q?.subtotal ?? cart.subtotal;
    final delivery = q?.deliveryFee ?? cart.delivery;
    final total = q?.total ?? cart.total;
    final toFree = cart.rule.freeAbove > 0 && (q?.itemsTotal ?? cart.subtotal) < cart.rule.freeAbove ? cart.rule.freeAbove - (q?.itemsTotal ?? cart.subtotal) : 0.0;
    Widget row(String l, Widget r, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text(l, style: TextStyle(color: color ?? Brand.muted))),
            const SizedBox(width: 12),
            r,
          ]),
        );
    const green = TextStyle(color: Brand.veg, fontWeight: FontWeight.w700);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(border: Border.all(color: Brand.line), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Bill details', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          row('Item total', Text(rupees(subtotal))),
          if (q != null && q.itemDiscount > 0.004) row('Offer discount', Text('-${rupees(q.itemDiscount)}', style: green), color: Brand.veg),
          if (q != null && q.cartDiscount > 0.004)
            row(q.code != null ? 'Coupon ${q.code}' : (q.cartOffer ?? 'Order discount'), Text('-${rupees(q.cartDiscount)}', style: green), color: Brand.veg),
          if (q != null)
            for (final f in q.free) row('${f.name} x ${f.qty}', const Text('FREE', style: green), color: Brand.veg),
          row(
            'Delivery fee',
            delivery == 0 ? const Text('FREE', style: green) : Text(rupees(delivery)),
          ),
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('To pay', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text(rupees(total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ],
          ),
          if (q != null && q.savings > 0.004)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(color: const Color(0xFFE6F4EA), borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                const Icon(Icons.savings_outlined, size: 18, color: Brand.veg),
                const SizedBox(width: 8),
                Expanded(child: Text('You save ${rupees(q.savings)} on this order', style: const TextStyle(color: Brand.veg, fontSize: 13, fontWeight: FontWeight.w800))),
              ]),
            ),
          if (toFree > 0)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: Brand.accentTint, borderRadius: BorderRadius.circular(8)),
              child: Text('Add items worth ${rupees(toFree)} more for free delivery',
                  style: const TextStyle(color: Brand.accent, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }
}

/// A line's price in the cart: struck through and lowered when an offer takes something off it.
class LinePrice extends StatelessWidget {
  const LinePrice({super.key, required this.total, this.discount = 0});
  final double total;
  final double discount;

  @override
  Widget build(BuildContext context) {
    if (discount <= 0.004) return Text(rupees(total), style: const TextStyle(fontWeight: FontWeight.w600));
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(rupees(total), style: const TextStyle(fontSize: 12, color: Brand.muted, decoration: TextDecoration.lineThrough)),
      const SizedBox(width: 5),
      Text(rupees(total - discount), style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.veg)),
    ]);
  }
}

/// "Buy 2 get 1 applied" under a cart line.
class OfferApplied extends StatelessWidget {
  const OfferApplied(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.local_offer_rounded, size: 12, color: Brand.veg),
          const SizedBox(width: 4),
          Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Brand.veg, fontWeight: FontWeight.w700))),
        ]),
      );
}

/// A free item an offer adds: photo, name, which offer, and FREE (with what it is worth struck through).
class FreeItemRow extends StatelessWidget {
  const FreeItemRow(this.item, {super.key, this.size = 56});
  final FreeItem item;
  final double size;

  @override
  Widget build(BuildContext context) => Row(children: [
        Stack(clipBehavior: Clip.none, children: [
          ProductImage(url: item.image, size: size, radius: 12, fit: BoxFit.contain, outlined: true),
          Positioned(
            right: -4,
            top: -4,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: Brand.veg, shape: BoxShape.circle),
              child: const Icon(Icons.card_giftcard_rounded, size: 12, color: Colors.white),
            ),
          ),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${item.name}  x ${item.qty}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.25)),
            OfferApplied(item.offer),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: Brand.veg, borderRadius: BorderRadius.circular(6)),
            child: const Text('FREE', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 0.6)),
          ),
          if (item.worth > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(rupees(item.worth * item.qty), style: const TextStyle(fontSize: 12, color: Brand.muted, decoration: TextDecoration.lineThrough)),
            ),
        ]),
      ]);
}

/// Offers for the cart: "add 1 more to get ..." nudges and the coupon code box.
class CartOffers extends ConsumerStatefulWidget {
  const CartOffers({super.key});

  @override
  ConsumerState<CartOffers> createState() => _CartOffersState();
}

class _CartOffersState extends ConsumerState<CartOffers> {
  final _code = TextEditingController();
  bool _open = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _apply() {
    FocusScope.of(context).unfocus();
    if (_code.text.trim().isEmpty) return;
    ref.read(couponProvider.notifier).apply(_code.text);
  }

  @override
  Widget build(BuildContext context) {
    final q = currentQuote(ref);
    final code = ref.watch(couponProvider);
    final pending = ref.watch(quoteProvider).isLoading;
    final hints = q?.hints ?? const <String>[];
    final applied = code != null && q?.codeStatus == 'applied';
    final failed = code != null && q != null && !pending && q.codeStatus != 'applied' && q.codeStatus != 'none';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final h in hints)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: const Color(0xFFFFF4DE), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFF3D9A4))),
          child: Row(children: [
            const Icon(Icons.local_offer_outlined, size: 18, color: Brand.warn),
            const SizedBox(width: 8),
            Expanded(child: Text(h, style: const TextStyle(color: Color(0xFF7A4A06), fontSize: 13, fontWeight: FontWeight.w700))),
          ]),
        ),
      if (applied)
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          decoration: BoxDecoration(color: const Color(0xFFE6F4EA), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFB7DFC3))),
          child: Row(children: [
            const Icon(Icons.check_circle_rounded, size: 20, color: Brand.veg),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$code applied', style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.veg)),
                if (q!.cartDiscount > 0) Text('${rupees(q.cartDiscount)} off this order', style: const TextStyle(fontSize: 12.5, color: Brand.veg)),
              ]),
            ),
            TextButton(
              onPressed: () {
                _code.clear();
                ref.read(couponProvider.notifier).remove();
              },
              child: const Text('Remove'),
            ),
          ]),
        )
      else if (_open || code != null)
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _apply(),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')), LengthLimitingTextInputFormatter(20)],
                decoration: InputDecoration(
                  hintText: 'Coupon code',
                  prefixIcon: const Icon(Icons.confirmation_number_outlined, size: 20),
                  filled: true,
                  fillColor: Brand.page,
                  isDense: true,
                  errorText: failed ? (q.codeMessage ?? 'This code cannot be used.') : null,
                  errorMaxLines: 2,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: pending && code != null ? null : _apply,
                // the theme's buttons are full width; next to the field it is just wide enough
                style: FilledButton.styleFrom(minimumSize: const Size(88, 48)),
                child: pending && code != null ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Apply'),
              ),
            ),
          ]),
        ])
      else
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _open = true),
            icon: const Icon(Icons.confirmation_number_outlined, size: 18),
            label: const Text('Have a coupon code?'),
          ),
        ),
    ]);
  }
}
