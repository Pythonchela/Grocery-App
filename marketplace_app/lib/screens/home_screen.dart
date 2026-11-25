import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../data/storefront.dart';
import '../design/brand.g.dart';
import '../design/components.dart';
import '../design/theme.dart';
import '../design/tokens.g.dart';
import '../state/app_state.dart';
import '../widgets/category_shortcuts.dart';
import '../widgets/home_sections.dart';
import '../widgets/product_card.dart';
import '../widgets/product_grid.dart';
import '../widgets/quick_home.dart';
import 'address_screen.dart';
import 'category_screen.dart';
import 'product_detail_screen.dart';
import 'notifications_screen.dart';
import 'reels_screen.dart';
import 'search_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Category> _categories = [];
  List<Product> _trending = [];
  List<Product> _featured = [];
  List<Product> _forYou = [];
  HomeLayout _layout = HomeLayout.plan(const []);
  bool _hasReels = false;
  bool _vegOnly = false;
  bool _offersOnly = false;
  bool _loading = true;
  Category? _tab;
  String? _error;

  bool _wasSignedIn = AppState.instance.isSignedIn;

  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_onAuthChanged);
    _load();
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    final signedIn = AppState.instance.isSignedIn;
    if (signedIn == _wasSignedIn) return;
    _wasSignedIn = signedIn;
    if (signedIn) {
      _loadForYou();
    } else if (mounted) {
      setState(() => _forYou = []);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Fired together rather than awaited in sequence: three round trips at
      // 200ms each is a visibly slower first paint than one.
      final results = await Future.wait([
        ApiClient.request('/categories'),
        ApiClient.request('/recommendations/trending')
            .catchError((_) => <dynamic>[]),
        ApiClient.request('/products', query: {'per_page': '30'}),
        // The admin's Storefront Builder layout. Empty (or failing) means the
        // built-in layout below, so the home page is never blank.
        ApiClient.request('/storefront/sections')
            .catchError((_) => <dynamic>[]),
        ApiClient.request('/reels', query: {'per_page': '1'}, envelope: true)
            .catchError((_) => <String, dynamic>{}),
      ]);

      if (!mounted) return;
      setState(() {
        _trending =
            (results[1] as List).map((p) => Product.fromJson(p)).toList();
        _featured =
            (results[2] as List).map((p) => Product.fromJson(p)).toList();
        _categories = Category.withCoverPhotos(
          (results[0] as List).map((c) => Category.fromJson(c)).toList(),
          [..._featured, ..._trending],
        );
        _layout = HomeLayout.plan(HomeSection.parseList(results[3]));
        final reelsMeta = (results[4] as Map)['meta'];
        _hasReels = reelsMeta is Map && ((reelsMeta['total'] as num?) ?? 0) > 0;
        _loading = false;
      });
      _loadForYou();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// Personalised picks need a signed-in shopper; for everyone else the
  /// trending rail already covers the slot.
  Future<void> _loadForYou() async {
    if (!AppState.instance.isSignedIn) return;
    try {
      final data = await ApiClient.request('/recommendations/personalized',
          token: AppState.instance.token) as List;
      if (!mounted) return;
      setState(() => _forYou = data
          .map((p) => Product.fromJson(p as Map<String, dynamic>))
          .toList());
    } catch (_) {}
  }

  void _openProduct(Product p) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: p.id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ds;

    // The store's kind can arrive after the first paint (and changes when an
    // admin switches it), so the body listens to it.
    return Scaffold(
      body: AnimatedBuilder(
        animation: AppState.instance,
        builder: (context, _) => RefreshIndicator(
          onRefresh: _load,
          color: c.accent,
          child: CustomScrollView(
            slivers: [
              // The yellow header scrolls away with the page; only the search box stays pinned.
              SliverAppBar(
                pinned: true,
                backgroundColor: Color.lerp(c.highlight, c.canvas, 0.6),
                surfaceTintColor: Colors.transparent,
                systemOverlayStyle: SystemUiOverlayStyle.dark
                    .copyWith(statusBarColor: Colors.transparent),
                automaticallyImplyLeading: false,
                toolbarHeight: 0,
                expandedHeight: 62 + 56,
                flexibleSpace: DecoratedBox(
                  decoration: quickHeaderDecoration(c),
                  child: LayoutBuilder(builder: (context, box) {
                    // The title fades out as the header slides up, so it never sits under the status bar.
                    final collapsed = MediaQuery.paddingOf(context).top + 56;
                    final show =
                        ((box.maxHeight - collapsed) / 62).clamp(0.0, 1.0);
                    return Opacity(
                      opacity: show,
                      child: Stack(
                        children: [
                          Positioned(
                            left: DsSpace.s4,
                            right: DsSpace.s3,
                            bottom: 56,
                            height: 62,
                            // A fixed-height header: its words grow only a little with the system font.
                            child: MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.1,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          '${DsBrand.name} delivery in',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: DsText.xs,
                                              fontWeight: DsWeight.semibold,
                                              color: c.onHighlight),
                                        ),
                                        Text(
                                          readyRange([
                                                ..._featured,
                                                ..._trending
                                              ]) ??
                                              'minutes',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: DsFont.display,
                                            fontSize: 24,
                                            height: 1.1,
                                            fontWeight: DsWeight.black,
                                            color: c.onHighlight,
                                          ),
                                        ),
                                        if (AppState.instance.isSignedIn &&
                                            (AppState.instance.user?.name ?? '')
                                                .trim()
                                                .isNotEmpty)
                                          InkWell(
                                            onTap: () => Navigator.of(context)
                                                .push(MaterialPageRoute(
                                                    builder: (_) =>
                                                        const AddressScreen())),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    'Deliver to ${AppState.instance.user!.name.trim().split(RegExp(r'\s+')).first}',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            DsWeight.semibold,
                                                        color: c.onHighlight),
                                                  ),
                                                ),
                                                Icon(Icons.keyboard_arrow_down,
                                                    size: 14,
                                                    color: c.onHighlight),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  // Order and delivery news live behind the bell; the dot says
                                  // there is something unread.
                                  AnimatedBuilder(
                                    animation: AppState.instance,
                                    builder: (context, _) => IconButton.filled(
                                      visualDensity: VisualDensity.compact,
                                      style: IconButton.styleFrom(
                                        backgroundColor:
                                            Colors.white.withValues(alpha: 0.6),
                                        foregroundColor: c.onHighlight,
                                      ),
                                      tooltip: AppState.instance
                                                  .unreadNotifications >
                                              0
                                          ? 'Notifications (${AppState.instance.unreadNotifications} unread)'
                                          : 'Notifications',
                                      icon: Badge(
                                        isLabelVisible: AppState
                                                .instance.unreadNotifications >
                                            0,
                                        smallSize: 8,
                                        backgroundColor: c.danger,
                                        child: const Icon(
                                            Icons.notifications_none,
                                            size: 22),
                                      ),
                                      onPressed: () async {
                                        await Navigator.of(context).push(
                                            MaterialPageRoute(
                                                builder: (_) =>
                                                    const NotificationsScreen()));
                                        AppState.instance.refreshUnread();
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(56),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                        DsSpace.s4, 0, DsSpace.s4, 10),
                    child: QuickSearchBar(
                      hints: [
                        ...{
                          for (final p in [..._featured, ..._trending])
                            p.title.replaceFirst('Sample: ', '')
                        }.take(5),
                      ],
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SearchScreen()),
                      ),
                    ),
                  ),
                ),
              ),
              // The aisle tabs scroll away with the header.
              SliverToBoxAdapter(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.lerp(c.highlight, c.canvas, 0.6)!,
                        c.canvas
                      ],
                    ),
                  ),
                  child: QuickTabs(
                    categories: _categories,
                    selected: _tab,
                    onSelected: (category) => setState(() => _tab = category),
                  ),
                ),
              ),
              if (_error != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(DsSpace.s4),
                    child: Column(
                      children: [
                        BxAlert(_error!,
                            title: 'Could not reach the store',
                            tone: BxTone.danger),
                        const SizedBox(height: DsSpace.s3),
                        BxButton(
                            label: 'Try again',
                            onPressed: _load,
                            size: BxButtonSize.sm),
                      ],
                    ),
                  ),
                ),
              if (!_layout.isEmpty && !_loading) ...[
                ..._sectionSlivers(),
                if (_layout.needsCatalogue)
                  ..._catalogueSlivers(withReels: !_layout.hasReelsSection)
                else
                  const SliverToBoxAdapter(
                      child: SizedBox(height: DsSpace.s10)),
              ] else ...[
                if (_loading)
                  const SliverToBoxAdapter(child: _HomeSkeleton())
                else
                  ..._catalogueSlivers(withReels: true),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The app's own categories and product lists: the whole home page when the
  /// admin has no layout, and what follows a layout that shows no products.
  List<Widget> _catalogueSlivers({required bool withReels}) {
    bool keep(Product p) =>
        !(_vegOnly && (p.diet == 'non_veg' || p.diet == 'egg')) &&
        !(_offersOnly && p.discount <= 0);

    // A new shop has no sales to rank yet, so its first items stand in: ADD is always on the home page.
    // What sells first, topped up from the rest of the shop so the rail is never one lonely card.
    final seen = <String>{};
    final popular = [..._trending, ..._featured]
        .where((p) => seen.add(p.id))
        .take(10)
        .where(keep)
        .toList();
    final forYou = _forYou.where(keep).toList();
    final shown = _featured.where(keep).toList();
    final byCategory = <Category, List<Product>>{
      for (final category in _categories)
        if (_tab == null || _tab!.slug == category.slug)
          category:
              shown.where((p) => p.categoryName == category.name).toList(),
    };
    void open(Category category) =>
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                CategoryScreen(category: category, siblings: _categories)));

    // The banner: what is on offer, then a slide for each category that has a picture.
    final deals = shown.where((p) => p.discount >= 10 && p.inStock).toList()
      ..sort((a, b) => b.discount.compareTo(a.discount));
    final eta = readyRange([..._featured, ..._trending]);
    final slides = <QuickSlide>[
      QuickSlide(
        title: deals.isEmpty
            ? 'Fresh, fast and at your door'
            : 'Great prices, every day',
        subtitle:
            eta == null ? 'Order now and track it live' : 'Delivered in $eta',
        button: 'Order now',
        upTo: deals.isEmpty ? null : deals.first.discount,
        imageUrl: (deals.isEmpty ? shown : deals)
            .where((p) => p.hasPhoto)
            .firstOrNull
            ?.image,
        colours: const [
          Color(0xFF0A5C16),
          Color(0xFF0C831F),
          Color(0xFF2FA84A)
        ],
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const SearchScreen())),
      ),
      for (final (i, category)
          in _categories.where((c) => c.imageUrl != null).take(3).indexed)
        QuickSlide(
          title: category.name,
          subtitle: 'Browse everything in ${category.name}',
          button: 'Explore',
          imageUrl: category.imageUrl,
          colours: i.isEven
              ? const [Color(0xFF7A3E00), Color(0xFFB35F00), Color(0xFFE08A1E)]
              : const [Color(0xFF3B1E6B), Color(0xFF5B2FA3), Color(0xFF8A5CD6)],
          onTap: () => open(category),
        ),
    ];

    return [
      if (_tab == null) ...[
        const SliverToBoxAdapter(child: SizedBox(height: DsSpace.s3)),
        SliverToBoxAdapter(child: QuickBanner(slides: slides)),
      ],
      SliverToBoxAdapter(
        child: QuickToolbar(
          vegOnly: _vegOnly,
          offersOnly: _offersOnly,
          onVeg: (v) => setState(() => _vegOnly = v),
          onOffers: (v) => setState(() => _offersOnly = v),
        ),
      ),
      if (_tab == null) ...[
        const SliverToBoxAdapter(
            child: QuickHeading(title: 'Shop by category')),
        SliverToBoxAdapter(
            child:
                QuickCategoryGrid(categories: _categories, onSelected: open)),
        SliverToBoxAdapter(
            child: QuickSection(
                title: 'Popular right now',
                products: popular,
                onTap: _openProduct)),
      ],
      if (withReels && _hasReels)
        SliverToBoxAdapter(
          child: ReelsPromo(
            section:
                const HomeSection(id: 'reels', type: HomeSectionType.reels),
            onOpen: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ReelsScreen()),
            ),
          ),
        ),
      if (_tab == null)
        SliverToBoxAdapter(
            child: QuickSection(
                title: 'Picked for you',
                products: forYou,
                onTap: _openProduct)),
      if (_tab == null)
        for (final entry in byCategory.entries)
          SliverToBoxAdapter(
            child: looksLikeFood(entry.value)
                ? QuickDishRail(
                    title: entry.key.name,
                    subtitle: 'Hot and fresh, made to order',
                    products: entry.value.take(10).toList(),
                    onTap: _openProduct,
                    onSeeAll: () => open(entry.key),
                  )
                : QuickSection(
                    title: entry.key.name,
                    products: entry.value.take(10).toList(),
                    onTap: _openProduct,
                    onSeeAll: () => open(entry.key),
                  ),
          )
      else ...[
        // One aisle picked: all of it, two to a row.
        SliverToBoxAdapter(child: QuickHeading(title: _tab!.name)),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: DsSpace.s4),
          sliver: SliverGrid.builder(
            gridDelegate: productGridDelegate(context),
            itemCount: (byCategory[_tab] ?? const <Product>[]).length,
            itemBuilder: (context, i) {
              final p = byCategory[_tab]![i];
              return ProductCardTile(product: p, onTap: () => _openProduct(p));
            },
          ),
        ),
      ],
      if (!_loading && _error == null && popular.isEmpty && shown.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(DsSpace.s8),
            child: Center(
              child: Text('Nothing matches those filters right now.',
                  style: TextStyle(
                      fontSize: DsText.sm, color: context.ds.inkMuted)),
            ),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: DsSpace.s10)),
    ];
  }

  /// The home page as the admin laid it out, section by section.
  List<Widget> _sectionSlivers() {
    final slivers = <Widget>[];

    for (final section in _layout.sections) {
      final Widget? body = switch (section.type) {
        HomeSectionType.hero => PictureCard(
            title: section.title,
            subtitle: section.subtitle,
            imageUrl: section.imageUrl,
            aspectRatio: 4 / 3,
            large: true,
            onTap: _linkHandler(section.linkUrl),
          ),
        HomeSectionType.banner => PictureCard(
            title: section.title,
            subtitle: section.subtitle,
            imageUrl: section.imageUrl,
            aspectRatio: 16 / 7,
            onTap: _linkHandler(section.linkUrl),
          ),
        HomeSectionType.categoryGrid => _categories.isEmpty
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle(
                    title: section.title.isNotEmpty
                        ? section.title
                        : 'Shop by category',
                    subtitle: section.subtitle,
                  ),
                  CategoryShortcuts(
                    scrollable: true,
                    categories: _categories,
                    onSelected: (category) => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => CategoryScreen(
                                category: category, siblings: _categories))),
                  ),
                ],
              ),
        HomeSectionType.productRow => ProductRowSection(
            key: ValueKey(section.id),
            section: section,
            categories: _categories,
            onTap: _openProduct,
          ),
        HomeSectionType.reels => _hasReels
            ? ReelsPromo(
                section: section,
                onOpen: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ReelsScreen()),
                ),
              )
            : null,
        HomeSectionType.trust => TrustStrip(section: section),
      };

      if (body != null) slivers.add(SliverToBoxAdapter(child: body));
    }

    return slivers;
  }

  /// A tap handler for a section's `link_url`, or null when it is empty or not
  /// something the app can open.
  VoidCallback? _linkHandler(String? url) {
    final link = HomeLink.parse(url);
    if (link == null) return null;

    return () {
      final navigator = Navigator.of(context);
      switch (link) {
        case CategoryLink(:final slug):
          final category = _categories.where((c) => c.slug == slug).firstOrNull;
          if (category != null) {
            navigator.push(MaterialPageRoute(
                builder: (_) =>
                    CategoryScreen(category: category, siblings: _categories)));
          }
        case ProductLink(:final id):
          navigator.push(MaterialPageRoute(
              builder: (_) => ProductDetailScreen(productId: id)));
        case SearchLink(:final query):
          navigator.push(MaterialPageRoute(
              builder: (_) => SearchScreen(initialQuery: query)));
        case ReelsLink():
          navigator
              .push(MaterialPageRoute(builder: (_) => const ReelsScreen()));
      }
    };
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(DsSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BxSkeleton(width: 160, height: 20),
          const SizedBox(height: DsSpace.s4),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 5,
              separatorBuilder: (_, __) => const SizedBox(width: DsSpace.s3),
              itemBuilder: (_, __) => const BxSkeleton(
                  width: 60, height: 60, radius: DsRadius.cardAll),
            ),
          ),
          const SizedBox(height: DsSpace.s5),
          const BxSkeleton(width: 200, height: 20),
          const SizedBox(height: DsSpace.s4),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: DsSpace.s3,
            crossAxisSpacing: DsSpace.s3,
            childAspectRatio: 0.62,
            children: List.generate(
              4,
              (_) => const BxSkeleton(
                  height: double.infinity, radius: DsRadius.cardAll),
            ),
          ),
        ],
      ),
    );
  }
}
