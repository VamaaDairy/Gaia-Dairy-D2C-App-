import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../site_look.dart';
import '../theme.dart';

/// The pieces of gaiadairy.com's home page, for the app's home (experiment).

/// The website's customer care number (the green call button).
const sitePhone = '8085959595';

/// The navy strip along the very top: free delivery above the shop's amount.
class AnnouncementBar extends StatelessWidget {
  const AnnouncementBar({super.key, required this.freeAbove});
  final double freeAbove;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: Brand.accent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            freeAbove > 0 ? 'Free Delivery - For Orders Above ${rupees(freeAbove)} Within Raipur.' : 'Fresh From Our Farms, At Your Door Every Morning.',
            maxLines: 1,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 14.5),
          ),
        ),
      );
}

/// The website's green round call button.
class CallButton extends StatelessWidget {
  const CallButton({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 2),
        child: Material(
          color: Brand.gaiaGreen,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => launchUrl(Uri(scheme: 'tel', path: sitePhone)),
            child: const SizedBox(width: 40, height: 40, child: Icon(Icons.call_rounded, color: Colors.white, size: 22)),
          ),
        ),
      );
}

/// A centred section title in the website's Kamal display face, with a line under it.
class SiteTitle extends StatelessWidget {
  const SiteTitle(this.title, {super.key, this.subtitle, this.padding = const EdgeInsets.fromLTRB(20, 28, 20, 14)});
  final String title;
  final String? subtitle;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Column(children: [
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontFamily: displayFont, fontSize: 27, color: Brand.accent, height: 1.15)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: Brand.accent)),
          ],
        ]),
      );
}

/// The website's hero: the brass lota pouring milk over the whole range, edge to edge.
class SiteHero extends StatelessWidget {
  const SiteHero({super.key});

  @override
  Widget build(BuildContext context) => AspectRatio(aspectRatio: 1200 / 1180, child: Image.asset('assets/site/hero_mobile.png', fit: BoxFit.cover, alignment: Alignment.topCenter, cacheWidth: 1200));
}

/// The navy band with brush-stroke edges and the four trust badges: 32 quality checks, FSSAI, local family
/// farms, ISO.
class TrustBand extends StatelessWidget {
  const TrustBand({super.key});

  Widget _edge({bool flip = false}) => Transform.flip(
        flipY: flip,
        child: Image.asset('assets/site/deco/brush.png', width: double.infinity, height: 20, fit: BoxFit.fill, cacheWidth: 1500),
      );

  @override
  Widget build(BuildContext context) => Transform.translate(
        // the top edge overlaps the hero, as on the website
        offset: const Offset(0, -18),
        child: Column(children: [
          _edge(),
          Container(
            color: Brand.accent,
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
            child: Row(children: [
              for (final b in siteTrust) Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Image.asset(b, height: 74, fit: BoxFit.contain))),
            ]),
          ),
          // overlap a pixel so no hairline shows between the band and its edge
          Transform.translate(offset: const Offset(0, -1), child: _edge(flip: true)),
        ]),
      );
}

/// "The Purity You Can See. The Taste You'll Never Forget." - the website's lifestyle photos, each on a
/// lavender bar with the product and its price; tapping opens the product.
class PurityRow extends StatelessWidget {
  const PurityRow({super.key, required this.products, required this.onOpen});
  final List<Product> products;
  final void Function(Product) onOpen;

  @override
  Widget build(BuildContext context) {
    final cards = <(String, Product)>[];
    for (final l in siteLooks) {
      final words = l.match.split(' ');
      final p = products.where((p) => words.every(p.name.toLowerCase().contains)).firstOrNull;
      if (p != null && !cards.any((c) => c.$2.sku == p.sku)) cards.add((l.asset, p));
    }
    if (cards.isEmpty) return const SizedBox.shrink();
    final w = (MediaQuery.sizeOf(context).width * 0.62).clamp(200.0, 300.0);
    return Column(children: [
      const SiteTitle('The Purity You Can See. The Taste You\'ll Never Forget.'),
      SizedBox(
        height: w * 4 / 3 + 64,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: cards.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final (img, p) = cards[i];
            return GestureDetector(
              onTap: () => onOpen(p),
              child: SizedBox(
                width: w,
                child: Column(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(aspectRatio: 3 / 4, child: Image.asset(img, fit: BoxFit.cover, cacheWidth: 600)),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 56,
                    padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
                    decoration: BoxDecoration(color: Brand.lavender, borderRadius: BorderRadius.circular(10)),
                    child: Row(children: [
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: Brand.accent)),
                          Text(rupees(p.price), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Brand.accent)),
                        ]),
                      ),
                      Container(
                        width: 26,
                        height: 26,
                        decoration: const BoxDecoration(color: Brand.accent, shape: BoxShape.circle),
                        child: const Icon(Icons.add_rounded, color: Colors.white, size: 18),
                      ),
                    ]),
                  ),
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

/// "Why Families Choose Gaia": the website's four line icons with a line each, two by two.
class WhyGaia extends StatelessWidget {
  const WhyGaia({super.key, required this.freeAbove});
  final double freeAbove;

  @override
  Widget build(BuildContext context) {
    Widget item(({String icon, String title, String text}) w) {
      final text = w.title == 'Free Home Delivery' && freeAbove > 0 ? 'In Raipur on orders above ${rupees(freeAbove)}' : w.text;
      return Column(children: [
        SizedBox(
          height: 64,
          width: 120,
          child: w.icon.endsWith('.svg') ? SvgPicture.asset(w.icon, height: 56, fit: BoxFit.contain) : Image.asset(w.icon, height: 64, fit: BoxFit.contain),
        ),
        const SizedBox(height: 10),
        Text(w.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Brand.accent)),
        const SizedBox(height: 2),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Brand.accent, height: 1.35)),
      ]);
    }

    return Container(
      margin: const EdgeInsets.only(top: 18),
      color: const Color(0xFFF6F5EC),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 26),
      child: Column(children: [
        const SiteTitle('Why Families Choose Gaia', padding: EdgeInsets.fromLTRB(4, 26, 4, 18)),
        for (var r = 0; r < siteWhy.length; r += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 22),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: item(siteWhy[r])),
              const SizedBox(width: 14),
              Expanded(child: r + 1 < siteWhy.length ? item(siteWhy[r + 1]) : const SizedBox.shrink()),
            ]),
          ),
      ]),
    );
  }
}
