import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../banner_carousel.dart';
import '../models.dart';
import '../store/account.dart';
import '../store/cart.dart';
import '../store/catalog.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import 'account_screen.dart';
import 'cart_screen.dart';
import 'my_calendar_screen.dart';
import 'orders_screen.dart';
import 'product_screen.dart';
import 'products_screen.dart';
import 'site_sections.dart';

/// The app's frame: Home, Products, Calendar, Orders and Account, with the cart bar floating above the tabs
/// on Home and Products.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;

  /// The category the Products tab shows (null: the first one).
  String? _productsCategory;

  void _openCategory(String? name) => setState(() {
        _tab = 1;
        if (name != null) _productsCategory = name;
      });

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // the saved menu is already on screen; this only refreshes it if it is stale
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back in the app: refresh the menu if it has gone stale (prices, stock).
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _load();
  }

  Future<void> _load({bool force = false}) => ref.read(catalogProvider.notifier).load(force: force);

  @override
  Widget build(BuildContext context) {
    // whenever the menu changes, the cart follows: current prices, delivery rule, nothing that's gone
    ref.listen(catalogProvider, (prev, next) {
      if (identical(prev?.catalog, next.catalog) || next.catalog == null) return;
      final cart = ref.read(cartProvider.notifier);
      cart.setRule(next.rule);
      cart.syncWith(next.products);
    });
    return Scaffold(
      body: IndexedStack(index: _tab, children: [
        for (final (i, tab) in [
          MenuScreen(onRetry: () => _load(force: true), onOpenCategory: _openCategory),
          ProductsScreen(category: _productsCategory, onCategory: (c) => setState(() => _productsCategory = c), onRetry: () => _load(force: true)),
          const MyCalendarScreen(),
          const OrdersScreen(),
          const AccountScreen(),
        ].indexed)
          // the same product photo sits on more than one tab: only the shown tab's photos fly to the product page
          HeroMode(enabled: i == _tab, child: tab),
      ]),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_tab <= 1) const CartBar(),
          DecoratedBox(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Brand.line))),
            child: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) {
                setState(() => _tab = i);
                if (i == 3) ref.read(accountProvider.notifier).refresh();
              },
              destinations: [
                const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
                const NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'Products'),
                const NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Calendar'),
                const NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Orders'),
                const NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'Account'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MenuScreen extends ConsumerStatefulWidget {
  const MenuScreen({super.key, required this.onRetry, required this.onOpenCategory});
  final Future<void> Function() onRetry;

  /// Opens the Products tab on this category.
  final ValueChanged<String?> onOpenCategory;

  @override
  ConsumerState<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends ConsumerState<MenuScreen> {
  final _search = TextEditingController();
  bool _searchOpen = false;

  void _closeSearch() => setState(() {
        _searchOpen = false;
        _search.clear();
      });

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final count = ref.watch(cartProvider.select((c) => c.count));

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Brand.accent,
        onRefresh: widget.onRetry,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // the website's navy strip
            SliverToBoxAdapter(child: AnnouncementBar(freeAbove: catalog.rule.freeAbove)),
            SliverAppBar(
              floating: true,
              snap: true,
              toolbarHeight: 76,
              titleSpacing: 12,
              centerTitle: true,
              automaticallyImplyLeading: false,
              leadingWidth: _searchOpen ? 0 : 64,
              leading: _searchOpen
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: IconButton(tooltip: 'Search', onPressed: () => setState(() => _searchOpen = true), icon: const Icon(Icons.search_rounded, size: 28, color: Brand.accent)),
                    ),
              title: _searchOpen
                  ? TextField(
                      controller: _search,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: "Search milk, paneer, ghee, dahi…",
                        suffixIcon: IconButton(icon: const Icon(Icons.close_rounded), tooltip: 'Close search', onPressed: _closeSearch),
                      ),
                    )
                  : Image.asset('assets/images/gaia-logo.png', height: 56, fit: BoxFit.contain),
              actions: [
                if (!_searchOpen) const CallButton(),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: IconButton(
                    tooltip: 'Cart',
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CartScreen())),
                    icon: Badge(
                      isLabelVisible: count > 0,
                      label: Text('$count'),
                      backgroundColor: Brand.gaiaGreen,
                      child: const Icon(Icons.shopping_bag_outlined, size: 28, color: Brand.accent),
                    ),
                  ),
                ),
              ],
            ),
            ..._body(catalog),
          ],
        ),
      ),
    );
  }

  /// While the very first menu loads: the page's shape in soft shimmer.
  List<Widget> _skeleton() {
    final w = (MediaQuery.sizeOf(context).width - 46) / 2;
    return [
      const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 0), child: Skeleton(height: 190, radius: 22))),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Row(children: [for (var i = 0; i < 4; i++) const Expanded(child: Padding(padding: EdgeInsets.symmetric(horizontal: 5), child: Skeleton(height: 84, radius: 18)))]),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        sliver: SliverGrid.count(
          crossAxisCount: 2,
          mainAxisSpacing: 18,
          crossAxisSpacing: 14,
          childAspectRatio: w / (w + 96),
          children: [
            for (var i = 0; i < 4; i++)
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AspectRatio(aspectRatio: 1, child: Skeleton(height: w, radius: 16)),
                const SizedBox(height: 12),
                Skeleton(width: w * 0.8),
                const SizedBox(height: 8),
                Skeleton(width: w * 0.4),
              ]),
          ],
        ),
      ),
    ];
  }

  List<Widget> _body(CatalogData catalog) {
    if (catalog.catalog == null) {
      if (catalog.loading || catalog.error == null) return _skeleton();
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: EmptyState(icon: Icons.wifi_off_rounded, title: 'No connection', message: catalog.error, action: 'Try again', onAction: widget.onRetry),
          ),
        ),
      ];
    }

    final term = _search.text.trim().toLowerCase();
    final searching = term.isNotEmpty;
    final shown = catalog.products.where((p) => !searching || '${p.name} ${p.category} ${p.subCategory}'.toLowerCase().contains(term)).toList();

    final groups = <String, List<Product>>{};
    for (final p in shown) {
      groups.putIfAbsent(p.category, () => []).add(p);
    }
    final tileW = (MediaQuery.sizeOf(context).width - 46) / 2;

    // a wide card and a peek of the next, so the row reads as one to swipe
    final rowW = ((MediaQuery.sizeOf(context).width - 32) * 0.86).clamp(260.0, 420.0);
    void open(Product p) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductScreen(product: p)));

    return [
      // the marketing banners, moving, edge to edge along the top, then the website's navy trust band
      if (!searching) ...[
        if (catalog.banners.isNotEmpty) SliverToBoxAdapter(child: BannerCarousel(banners: catalog.banners, fullBleed: true, onOpenCategory: widget.onOpenCategory)),
        SliverToBoxAdapter(child: Padding(padding: EdgeInsets.only(top: catalog.banners.isEmpty ? 0 : 18), child: const TrustBand())),
      ],
      if (!searching && catalog.categories.length > 1) ...[
        const SliverToBoxAdapter(child: SiteTitle('Shop By Category', subtitle: 'From Morning Chai To Evening Dessert')),
        SliverToBoxAdapter(child: CategoryGrid(categories: catalog.categories, onOpen: widget.onOpenCategory)),
      ],
      // the subscriptions calendar stays
      if (!searching) const SliverToBoxAdapter(child: QuickCalendar()),
      if (groups.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(icon: Icons.search_off_rounded, title: 'Nothing found', message: 'No product matches "${_search.text.trim()}". Try milk, paneer or ghee.'),
        )
      else if (!searching)
        // each category as a sideways row of wide cards; See all opens it on the Products tab
        for (final g in groups.entries) ...[
          SliverToBoxAdapter(
            child: SectionHeader(g.key, action: 'See all', onAction: () => widget.onOpenCategory(g.key), padding: const EdgeInsets.fromLTRB(16, 26, 4, 12)),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: ProductRowCard.height,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: g.value.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => ProductRowCard(product: g.value[i], width: rowW, onOpen: () => open(g.value[i])),
              ),
            ),
          ),
        ]
      else
        // search results as a grid
        for (final g in groups.entries) ...[
          SliverToBoxAdapter(child: SectionHeader(g.key, subtitle: '${g.value.length} ${g.value.length == 1 ? 'item' : 'items'}', padding: const EdgeInsets.fromLTRB(16, 26, 16, 12))),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 22, crossAxisSpacing: 14, mainAxisExtent: SiteProductCard.heightFor(tileW)),
              itemCount: g.value.length,
              itemBuilder: (_, i) => SiteProductCard(product: g.value[i], width: tileW, onOpen: () => open(g.value[i])),
            ),
          ),
        ],
      // the website's closing sections
      if (!searching) ...[
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.only(top: 22), child: Image.asset('assets/site/deco/village.png', fit: BoxFit.fitWidth, cacheWidth: 1200))),
        SliverToBoxAdapter(child: PurityRow(products: catalog.products, onOpen: open)),
        SliverToBoxAdapter(child: WhyGaia(freeAbove: catalog.rule.freeAbove)),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: 28)),
    ];
  }
}

/// Every category in one grid, all in view: big photos of the real packs on a cream circle, the name below. Three across
/// for a short list, four for a long one, more on a tablet.
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({super.key, required this.categories, required this.onOpen});
  final List<MenuCategory> categories;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final n = categories.length;
        final cols = box.maxWidth >= 600 ? 7 : (n == 4 || n > 6 ? 4 : 3);
        final w = math.min((box.maxWidth - 16) / cols, 132.0);
        return Center(
          heightFactor: 1,
          child: SizedBox(
            width: w * cols,
            child: Wrap(runSpacing: 6, children: [
              for (final c in categories) SizedBox(width: w, child: _CategoryCard(label: c.name, image: c.image, onTap: () => onOpen(c.name))),
            ]),
          ),
        );
      });
}

/// One category: the photo as wide as its place in the grid. Pressing it turns the whole tile Gaia blue, its name white.
class _CategoryCard extends StatefulWidget {
  const _CategoryCard({required this.label, required this.image, required this.onTap});
  final String label;
  final String? image;
  final VoidCallback onTap;

  @override
  State<_CategoryCard> createState() => _CategoryCardState();
}

class _CategoryCardState extends State<_CategoryCard> {
  bool _down = false;

  void _press(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapCancel: () => _press(false),
        onTap: () {
          _press(true);
          widget.onTap();
          // stay blue a moment, so the tap reads, then let go
          Future<void>.delayed(const Duration(milliseconds: 220), () {
            if (mounted) _press(false);
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.symmetric(horizontal: 1),
          padding: const EdgeInsets.fromLTRB(3, 4, 3, 6),
          decoration: BoxDecoration(color: _down ? Brand.accent : Colors.transparent, borderRadius: BorderRadius.circular(16)),
          child: SizedBox(
            width: double.infinity,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CategoryPhoto(url: widget.image, chosen: _down),
              const SizedBox(height: 6),
              Text(
                widget.label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w700, color: _down ? Colors.white : Brand.ink),
              ),
            ]),
          ),
        ),
      );
}
