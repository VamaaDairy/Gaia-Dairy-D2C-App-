import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../store/catalog.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import 'product_screen.dart';

/// The Products tab: categories down the left, the chosen category's products in a grid on the right.
/// Search looks through every category.
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key, required this.category, required this.onCategory, required this.onRetry});

  /// The chosen category; null means the first one.
  final String? category;
  final ValueChanged<String> onCategory;
  final Future<void> Function() onRetry;

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  static const _railWidth = 88.0;
  final _search = TextEditingController();

  /// Ghee's filter: all, cow or desi.
  String _gheeFilter = 'All';
  bool _searchOpen = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _closeSearch() => setState(() {
        _searchOpen = false;
        _search.clear();
      });

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final categories = catalog.categories;
    final current = categories.any((c) => c.name == widget.category) ? widget.category! : (categories.isEmpty ? null : categories.first.name);
    final term = _search.text.trim().toLowerCase();
    final shown = term.isNotEmpty
        ? catalog.products.where((p) => '${p.name} ${p.category} ${p.subCategory}'.toLowerCase().contains(term)).toList()
        : catalog.products.where((p) => p.category == current).toList();

    return SafeArea(
      bottom: false,
      child: Column(children: [
        // top bar: title and search
        SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            child: _searchOpen
                ? TextField(
                    controller: _search,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search all products',
                      suffixIcon: IconButton(icon: const Icon(Icons.close_rounded), tooltip: 'Close search', onPressed: _closeSearch),
                    ),
                  )
                : Row(children: [
                    Expanded(
                      child: Text(term.isEmpty ? (current ?? 'Products') : 'Products',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: displayFont, fontSize: 26, color: Brand.accent)),
                    ),
                    Material(
                      color: Brand.surface,
                      shape: const CircleBorder(),
                      child: IconButton(tooltip: 'Search', onPressed: () => setState(() => _searchOpen = true), icon: const Icon(Icons.search_rounded, size: 24)),
                    ),
                  ]),
          ),
        ),
        const Divider(height: 1, color: Brand.line),
        Expanded(child: _body(catalog, categories, current, shown, term)),
      ]),
    );
  }

  Widget _body(CatalogData catalog, List<MenuCategory> categories, String? current, List<Product> shown, String term) {
    if (catalog.catalog == null) {
      if (catalog.loading || catalog.error == null) return const Center(child: CircularProgressIndicator(color: Brand.accent));
      return Center(child: EmptyState(icon: Icons.wifi_off_rounded, title: 'No connection', message: catalog.error, action: 'Try again', onAction: widget.onRetry));
    }
    final gridW = MediaQuery.sizeOf(context).width - _railWidth - 1;
    final cardW = (gridW - 12 * 3) / 2;

    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // the category rail
      SizedBox(
        width: _railWidth,
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: categories.length,
          itemBuilder: (_, i) {
            final c = categories[i];
            return _RailItem(
              category: c,
              selected: term.isEmpty && c.name == current,
              onTap: () {
                if (_searchOpen) _closeSearch();
                widget.onCategory(c.name);
              },
            );
          },
        ),
      ),
      const VerticalDivider(width: 1, color: Brand.line),
      Expanded(
        child: RefreshIndicator(
          color: Brand.accent,
          onRefresh: () => ref.read(catalogProvider.notifier).load(force: true),
          child: shown.isEmpty
              ? ListView(children: [
                  const SizedBox(height: 60),
                  EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Nothing found',
                    message: term.isEmpty ? 'No products in this category yet.' : 'No product matches "${_search.text.trim()}".',
                  ),
                ])
              : term.isEmpty && splitFor(current) != null
                  ? _split(splitFor(current)!, shown, cardW, current!)
                  : GridView.builder(
                  // a new category starts at its top
                  key: ValueKey('products-${term.isEmpty ? current : 'search'}'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 28),
                  // the website's cards, two across
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 20, mainAxisExtent: SiteProductCard.heightFor(cardW)),
                  itemCount: shown.length,
                  itemBuilder: (_, i) => SiteProductCard(
                    product: shown[i],
                    width: cardW,
                    onOpen: () => _open(shown[i]),
                  ),
                ),
        ),
      ),
    ]);
  }

  void _open(Product p) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductScreen(product: p)));

  /// A category shown as two kinds side by side (Dahi | Kadhi Dahi, Desi | Cow Ghee); Ghee also has filter chips.
  Widget _split(ProductSplit split, List<Product> shown, double cardW, String category) {
    final left = [for (final p in shown) if (!split.isRight(p)) p];
    final right = [for (final p in shown) if (split.isRight(p)) p];
    final filter = split.filters.isEmpty ? 'All' : _gheeFilter;
    final only = filter == 'All' ? null : (filter == split.rightFilter ? right : left);

    Widget column(String title, List<Product> items) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(title, style: const TextStyle(fontFamily: displayFont, fontSize: 19, color: Brand.accent, height: 1.1)),
          ),
          for (final p in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: SizedBox(height: SiteProductCard.heightFor(cardW), child: SiteProductCard(product: p, width: cardW, onOpen: () => _open(p))),
            ),
        ]);

    return ListView(
      // a new category (or filter) starts at its top
      key: ValueKey('products-$category-$filter'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
      children: [
        if (split.filters.isNotEmpty) ...[
          Wrap(spacing: 8, children: [
            for (final f in split.filters)
              ChoiceChip(
                label: Text(f),
                selected: filter == f,
                showCheckmark: false,
                backgroundColor: Brand.page,
                selectedColor: Brand.accent,
                side: BorderSide(color: filter == f ? Brand.accent : Brand.line, width: 1.4),
                labelStyle: TextStyle(fontFamily: appFont, fontSize: 14, fontWeight: FontWeight.w700, color: filter == f ? Colors.white : Brand.accent),
                onSelected: (_) => setState(() => _gheeFilter = f),
              ),
          ]),
          const SizedBox(height: 14),
        ],
        if (only != null)
          // one kind: the usual two-across grid
          Wrap(spacing: 12, runSpacing: 20, children: [
            for (final p in only) SizedBox(width: cardW, height: SiteProductCard.heightFor(cardW), child: SiteProductCard(product: p, width: cardW, onOpen: () => _open(p))),
          ])
        else
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: cardW, child: column(split.leftTitle, left)),
            const SizedBox(width: 12),
            SizedBox(width: cardW, child: column(split.rightTitle, right)),
          ]),
      ],
    );
  }
}

/// How a category is shown as two kinds side by side, and (optionally) filtered to one.
class ProductSplit {
  const ProductSplit({required this.leftTitle, required this.rightTitle, required this.isRight, this.filters = const [], this.rightFilter = ''});
  final String leftTitle;
  final String rightTitle;

  /// The product goes in the right-hand column.
  final bool Function(Product) isRight;

  /// Filter chips ('All' first); [rightFilter] is the one that means the right-hand column.
  final List<String> filters;
  final String rightFilter;
}

/// Dahi: Dahi | Kadhi Dahi. Ghee: Desi Ghee | Cow Ghee, with All / Cow / Desi. Others: none (the usual grid).
ProductSplit? splitFor(String? category) {
  final c = (category ?? '').toLowerCase();
  if (c == 'dahi') {
    return ProductSplit(leftTitle: 'Dahi', rightTitle: 'Kadhi Dahi', isRight: (p) => p.name.toLowerCase().contains('kadhi'));
  }
  if (c == 'ghee') {
    return ProductSplit(
      leftTitle: 'Desi Ghee',
      rightTitle: 'Cow Ghee',
      isRight: (p) => p.name.toLowerCase().contains('cow'),
      filters: const ['All', 'Cow', 'Desi'],
      rightFilter: 'Cow',
    );
  }
  return null;
}

/// One category in the rail: its photo in a rounded box (plain; the name goes bold and a bar marks it), the name below.
class _RailItem extends StatelessWidget {
  const _RailItem({required this.category, required this.selected, required this.onTap});
  final MenuCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        // the chosen category on a solid Gaia-blue tile, its name in white
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          margin: const EdgeInsets.fromLTRB(6, 4, 6, 4),
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
          decoration: BoxDecoration(color: selected ? Brand.accent : Colors.transparent, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            SizedBox(width: 58, height: 58, child: ProductImage(url: category.image, radius: 10, fit: BoxFit.contain, transparent: true)),
            const SizedBox(height: 6),
            Text(
              category.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, height: 1.15, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? Colors.white : Brand.ink),
            ),
          ]),
        ),
      );
}
