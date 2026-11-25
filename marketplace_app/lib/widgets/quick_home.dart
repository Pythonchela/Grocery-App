import 'dart:async';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../design/theme.dart';
import '../design/tokens.g.dart';
import 'category_shortcuts.dart';
import 'diet_mark.dart';
import 'product_add_control.dart';
import 'product_rail.dart';

/// The pieces of the food and grocery app's home page, drawn the way the quick-delivery apps draw
/// theirs: a yellow header with the delivery time and a search box whose hint changes, category tabs
/// with a picture each, banners, rounded category tiles, and rails of products with ADD on every one.
/// Dishes get big picture cards, the way food-ordering apps show them. The shopper hungry or out of
/// milk gets the answer to "how fast" first, search one tap away, and ADD within reach.

/// "15–25 min", from the preparation times the products themselves declare; null when none do.
String? readyRange(Iterable<Product> products) {
  final minutes =
      products.map((p) => p.prepMinutes).where((m) => m > 0).toList()..sort();
  if (minutes.isEmpty) return null;
  final low = minutes.first;
  final high = minutes.last;
  return low == high ? '$low min' : '$low–$high min';
}

/// True when most of a category's goods are dishes made to order (they carry a veg / non-veg mark
/// and take a while to prepare), so the page shows them as dish cards rather than as shelf items.
/// Fruit and milk carry a veg mark too, but they are ready in minutes, so they stay on the shelf.
bool looksLikeFood(List<Product> products) =>
    products.isNotEmpty &&
    products.where((p) => p.diet != null && p.prepMinutes >= 15).length * 2 >=
        products.length;

/// The header's colours: the brand's warm yellow fading into the page.
BoxDecoration quickHeaderDecoration(DsColors c) => BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          c.highlight,
          c.highlight,
          Color.lerp(c.highlight, c.canvas, 0.6)!
        ],
        stops: const [0, 0.55, 1],
      ),
    );

/// The search box that sits in the pinned header. It is a button that opens the search page, and its
/// hint walks through a few of the shop's own products ("Search 'Margherita Pizza'").
class QuickSearchBar extends StatefulWidget {
  /// Switched off in tests: a timer that never stops would keep them from settling.
  static bool cycles = true;

  final List<String> hints;
  final VoidCallback onTap;

  const QuickSearchBar({super.key, required this.hints, required this.onTap});

  @override
  State<QuickSearchBar> createState() => _QuickSearchBarState();
}

class _QuickSearchBarState extends State<QuickSearchBar> {
  Timer? _timer;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    if (QuickSearchBar.cycles) {
      _timer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (mounted && widget.hints.length > 1) setState(() => _i++);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ds;
    final hint = widget.hints.isEmpty
        ? 'Search for products'
        : 'Search "${widget.hints[_i % widget.hints.length]}"';
    return Semantics(
      button: true,
      label: 'Search',
      child: Material(
        color: c.surface,
        elevation: 0,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: widget.onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: DsSpace.s3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.line),
            ),
            child: Row(
              children: [
                Icon(Icons.search, size: 20, color: c.ink),
                const SizedBox(width: DsSpace.s2),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position:
                            Tween(begin: const Offset(0, 0.4), end: Offset.zero)
                                .animate(animation),
                        child: child,
                      ),
                    ),
                    child: Align(
                      key: ValueKey(hint),
                      alignment: Alignment.centerLeft,
                      child: Text(hint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: DsText.base, color: c.inkSubtle)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Veg only / Offers: the quick filters that sit above the product rails.
class QuickToolbar extends StatelessWidget {
  final bool vegOnly;
  final bool offersOnly;
  final ValueChanged<bool> onVeg;
  final ValueChanged<bool> onOffers;

  const QuickToolbar({
    super.key,
    required this.vegOnly,
    required this.offersOnly,
    required this.onVeg,
    required this.onOffers,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ds;

    Widget chip(
        {required String label,
        required bool on,
        required VoidCallback onTap,
        Widget? leading}) {
      return Material(
        color: on ? c.accentSoft : c.surface,
        borderRadius: DsRadius.pillAll,
        child: InkWell(
          borderRadius: DsRadius.pillAll,
          onTap: onTap,
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: DsSpace.s3),
            decoration: BoxDecoration(
              borderRadius: DsRadius.pillAll,
              border: Border.all(color: on ? c.accent : c.line),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leading != null) ...[
                  leading,
                  const SizedBox(width: DsSpace.s2)
                ],
                Text(label,
                    style: TextStyle(
                        fontSize: DsText.xs,
                        fontWeight: DsWeight.semibold,
                        color: on ? c.accent : c.inkMuted)),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(DsSpace.s4, DsSpace.s3, DsSpace.s4, 0),
      child: Wrap(
        spacing: DsSpace.s2,
        runSpacing: DsSpace.s2,
        children: [
          chip(
            label: 'Veg only',
            on: vegOnly,
            leading: const DietMark('veg', size: 12),
            onTap: () => onVeg(!vegOnly),
          ),
          chip(
            label: 'Offers',
            on: offersOnly,
            leading: Icon(Icons.local_offer_outlined,
                size: 13, color: offersOnly ? c.accent : c.inkMuted),
            onTap: () => onOffers(!offersOnly),
          ),
        ],
      ),
    );
  }
}

/// One slide of the banner.
class QuickSlide {
  final String title;
  final String subtitle;
  final String button;
  final int? upTo;
  final String? imageUrl;
  final List<Color> colours;
  final VoidCallback onTap;

  const QuickSlide({
    required this.title,
    required this.subtitle,
    required this.button,
    required this.colours,
    required this.onTap,
    this.upTo,
    this.imageUrl,
  });
}

/// The banner under the header: a few slides that swipe, with dots. Every number on it is worked out
/// from the shop's own goods.
class QuickBanner extends StatefulWidget {
  /// Switched off in tests: a timer that never stops would keep them from settling.
  static bool autoplay = true;

  final List<QuickSlide> slides;
  const QuickBanner({super.key, required this.slides});

  @override
  State<QuickBanner> createState() => _QuickBannerState();
}

class _QuickBannerState extends State<QuickBanner> {
  final _controller = PageController(viewportFraction: 0.94);
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    if (QuickBanner.autoplay) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!mounted || widget.slides.length < 2 || !_controller.hasClients)
          return;
        _controller.animateToPage((_page + 1) % widget.slides.length,
            duration: const Duration(milliseconds: 450), curve: Curves.easeOut);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ds;
    if (widget.slides.isEmpty) return const SizedBox.shrink();
    final scale =
        (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 1.15);

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Column(
        children: [
          SizedBox(
            height: 132 * scale,
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.slides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) => _SlideCard(slide: widget.slides[i]),
            ),
          ),
          if (widget.slides.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: DsSpace.s2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < widget.slides.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 2.5),
                      width: i == _page ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _page ? c.primary : c.line,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SlideCard extends StatelessWidget {
  final QuickSlide slide;
  const _SlideCard({required this.slide});

  @override
  Widget build(BuildContext context) {
    final c = context.ds;
    final image = slide.imageUrl;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: slide.colours,
            ),
          ),
          child: InkWell(
            onTap: slide.onTap,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (image != null)
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: 150,
                    child: ShaderMask(
                      // The picture melts into the colour on its left edge.
                      shaderCallback: (rect) => const LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [Colors.transparent, Colors.black],
                        stops: [0, 0.45],
                      ).createShader(rect),
                      blendMode: BlendMode.dstIn,
                      child: Image.network(image,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const SizedBox.shrink()),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(DsSpace.s3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(slide.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontFamily: DsFont.display,
                                    fontSize: DsText.lg,
                                    height: 1.1,
                                    fontWeight: DsWeight.black,
                                    color: Colors.white)),
                            const SizedBox(height: 4),
                            Text(slide.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: DsText.xs,
                                    height: 1.25,
                                    color: Colors.white70)),
                            const SizedBox(height: DsSpace.s2),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: DsSpace.s3, vertical: 6),
                              decoration: BoxDecoration(
                                  color: c.highlight,
                                  borderRadius: BorderRadius.circular(8)),
                              child: Text(slide.button,
                                  style: TextStyle(
                                      fontSize: DsText.xs,
                                      fontWeight: DsWeight.bold,
                                      color: c.onHighlight)),
                            ),
                          ],
                        ),
                      ),
                      // Leaves room for the picture.
                      const SizedBox(width: 96),
                    ],
                  ),
                ),
                if (slide.upTo != null)
                  Positioned(
                    right: DsSpace.s3,
                    top: DsSpace.s3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                          color: c.highlight,
                          borderRadius: BorderRadius.circular(10)),
                      child: Text('Up to ${slide.upTo}% off',
                          style: TextStyle(
                              fontSize: DsText.xs,
                              fontWeight: DsWeight.black,
                              color: c.onHighlight)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Shop by category": every category as a rounded tile, four to a row, like the aisles of a shop.
class QuickCategoryGrid extends StatelessWidget {
  final List<Category> categories;
  final ValueChanged<Category> onSelected;

  const QuickCategoryGrid(
      {super.key, required this.categories, required this.onSelected});

  static const _tints = [
    Color(0xFFE7F4EA),
    Color(0xFFFFF3D1),
    Color(0xFFE6EFFB),
    Color(0xFFFBE7E3),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.ds;
    if (categories.isEmpty) return const SizedBox.shrink();

    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    final columns = scale > 1.5 ? 2 : 4;
    return Padding(
      padding: const EdgeInsets.fromLTRB(DsSpace.s4, DsSpace.s2, DsSpace.s4, 0),
      child: LayoutBuilder(builder: (context, box) {
        final tile = (box.maxWidth - DsSpace.s3 * (columns - 1)) / columns;
        return GridView.builder(
          // No implicit padding: a grid inside a scroll view otherwise adds the status bar's height on top.
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: categories.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: DsSpace.s3,
            crossAxisSpacing: DsSpace.s3,
            mainAxisExtent: tile + 36 * scale,
          ),
          itemBuilder: (context, i) {
            final category = categories[i];
            final image = category.imageUrl;
            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onSelected(category),
              child: Column(
                children: [
                  Container(
                    width: tile,
                    height: tile,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                        color: _tints[i % _tints.length],
                        borderRadius: BorderRadius.circular(16)),
                    child: image == null
                        ? Icon(
                            CategoryThumb.icons[category.iconUrl] ??
                                Icons.category_outlined,
                            color: c.accent,
                            size: 30)
                        : Padding(
                            padding: const EdgeInsets.all(5),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              child: Image.network(image,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Icon(
                                      Icons.category_outlined,
                                      color: c.accent,
                                      size: 30)),
                            ),
                          ),
                  ),
                  const SizedBox(height: DsSpace.s2),
                  Text(category.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: DsText.xs,
                          height: 1.2,
                          fontWeight: DsWeight.semibold,
                          color: c.ink)),
                ],
              ),
            );
          },
        );
      }),
    );
  }
}

/// The category tabs in the yellow header: "All", then one per aisle, each with its picture, the open
/// one in bold with a bar underneath.
class QuickTabs extends StatelessWidget {
  final List<Category> categories;
  final Category? selected;
  final ValueChanged<Category?> onSelected;

  const QuickTabs(
      {super.key,
      required this.categories,
      required this.selected,
      required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final c = context.ds;
    final scale =
        (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 1.3);

    Widget tab(Widget face, String label, bool on, VoidCallback onTap,
        {Key? key}) {
      return InkWell(
        key: key,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 56),
          padding: const EdgeInsets.symmetric(horizontal: DsSpace.s2),
          decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: on ? c.onHighlight : Colors.transparent, width: 3)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              face,
              const SizedBox(height: 3),
              Text(label,
                  maxLines: 1,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: on ? DsWeight.black : DsWeight.semibold,
                      color: on
                          ? c.onHighlight
                          : c.onHighlight.withValues(alpha: 0.72))),
            ],
          ),
        ),
      );
    }

    Widget face(Widget child) => Container(
          width: 24,
          height: 24,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.55),
              shape: BoxShape.circle),
          child: child,
        );

    return SizedBox(
      height: 54 * scale,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: DsSpace.s2),
        children: [
          tab(face(Icon(Icons.apps_rounded, size: 15, color: c.onHighlight)),
              'All', selected == null, () => onSelected(null),
              key: const ValueKey('quick-tab-all')),
          for (final category in categories)
            tab(
              face(category.imageUrl == null
                  ? Icon(
                      CategoryThumb.icons[category.iconUrl] ??
                          Icons.category_outlined,
                      size: 15,
                      color: c.onHighlight)
                  : Image.network(category.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Icon(
                          Icons.category_outlined,
                          size: 15,
                          color: c.onHighlight))),
              category.name,
              selected?.slug == category.slug,
              () => onSelected(category),
              key: ValueKey('quick-tab-${category.slug}'),
            ),
        ],
      ),
    );
  }
}

/// A heading with "See all >".
class QuickHeading extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onSeeAll;

  const QuickHeading(
      {super.key, required this.title, this.subtitle, this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    final c = context.ds;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          DsSpace.s4, DsSpace.s4, DsSpace.s3, DsSpace.s2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontFamily: DsFont.display,
                        fontSize: DsText.md,
                        fontWeight: DsWeight.black,
                        color: c.ink)),
                if (subtitle != null)
                  Text(subtitle!,
                      style: TextStyle(fontSize: DsText.xs, color: c.inkMuted)),
              ],
            ),
          ),
          if (onSeeAll != null)
            InkWell(
              onTap: onSeeAll,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: DsSpace.s2, vertical: 6),
                child: Row(
                  children: [
                    Text('See all',
                        style: TextStyle(
                            fontSize: DsText.sm,
                            fontWeight: DsWeight.bold,
                            color: c.accent)),
                    Icon(Icons.chevron_right, size: 18, color: c.accent),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A heading with "See all", then a rail of product tiles.
class QuickSection extends StatelessWidget {
  final String title;
  final List<Product> products;
  final void Function(Product) onTap;
  final VoidCallback? onSeeAll;

  const QuickSection({
    super.key,
    required this.title,
    required this.products,
    required this.onTap,
    this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        QuickHeading(title: title, onSeeAll: onSeeAll),
        ProductRail(products: products, onTap: onTap),
      ],
    );
  }
}

/// Dishes as big picture cards in a rail, the way food-ordering apps show them: the picture first with
/// the price on it, then the name, the rating and the time it takes.
class QuickDishRail extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Product> products;
  final void Function(Product) onTap;
  final VoidCallback? onSeeAll;

  const QuickDishRail({
    super.key,
    required this.title,
    this.subtitle,
    required this.products,
    required this.onTap,
    this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();
    final scale =
        (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 1.4);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        QuickHeading(title: title, subtitle: subtitle, onSeeAll: onSeeAll),
        SizedBox(
          height: 128 + 66 * scale,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: DsSpace.s4),
            itemCount: products.length,
            separatorBuilder: (_, __) => const SizedBox(width: DsSpace.s3),
            itemBuilder: (context, i) => _DishCard(
                product: products[i], onTap: () => onTap(products[i])),
          ),
        ),
      ],
    );
  }
}

class _DishCard extends StatelessWidget {
  final Product product;
  final VoidCallback onTap;
  const _DishCard({required this.product, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.ds;
    final p = product;
    final name = p.title.replaceFirst('Sample: ', '');
    final soldOut = !p.inStock;
    final time =
        p.prepMinutes > 0 ? '${p.prepMinutes}–${p.prepMinutes + 5} mins' : null;

    return SizedBox(
      width: 196,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 128,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColorFiltered(
                      colorFilter: soldOut
                          ? const ColorFilter.mode(
                              Colors.grey, BlendMode.saturation)
                          : const ColorFilter.mode(
                              Colors.transparent, BlendMode.dst),
                      child: Image.network(p.image,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Container(color: c.surfaceSunken)),
                    ),
                    // Dark at the bottom so the price reads on any picture.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xCC000000)],
                          stops: [0.45, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      bottom: 10,
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(
                              text: formatMoney(p.price),
                              style: const TextStyle(
                                  fontSize: DsText.md,
                                  fontWeight: DsWeight.black,
                                  color: Colors.white)),
                          if (p.mrp > p.price)
                            TextSpan(
                                text: '  ${formatMoney(p.mrp)}',
                                style: const TextStyle(
                                    fontSize: DsText.xs,
                                    color: Colors.white70,
                                    decoration: TextDecoration.lineThrough)),
                        ]),
                      ),
                    ),
                    if (p.discount > 0 && !soldOut)
                      Positioned(
                        left: 0,
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                              color: c.accent,
                              borderRadius: const BorderRadius.horizontal(
                                  right: Radius.circular(6))),
                          child: Text('${p.discount}% OFF',
                              style: TextStyle(
                                  fontSize: DsText.x2xs,
                                  fontWeight: DsWeight.black,
                                  color: c.onAccent)),
                        ),
                      ),
                    if (!soldOut)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: ProductAddControl(product: p, compact: true),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: DsSpace.s2),
            Row(
              children: [
                if (p.diet != null) ...[
                  DietMark(p.diet!, size: 14),
                  const SizedBox(width: 6)
                ],
                Expanded(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: DsText.base,
                          fontWeight: DsWeight.bold,
                          color: c.ink)),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                if (p.rating > 0) ...[
                  Container(
                    width: 18,
                    height: 18,
                    decoration:
                        BoxDecoration(color: c.success, shape: BoxShape.circle),
                    child: const Icon(Icons.star_rounded,
                        size: 12, color: Colors.white),
                  ),
                  const SizedBox(width: 4),
                  Text(p.rating.toStringAsFixed(1),
                      style: TextStyle(
                          fontSize: DsText.sm,
                          fontWeight: DsWeight.bold,
                          color: c.ink)),
                  Text('  •  ',
                      style: TextStyle(fontSize: DsText.sm, color: c.inkMuted)),
                ],
                if (time != null)
                  Flexible(
                    child: Text(time,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: DsText.sm,
                            fontWeight: DsWeight.bold,
                            color: c.ink)),
                  ),
              ],
            ),
            if (p.brand.isNotEmpty)
              Text(p.brand,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: DsText.xs, color: c.inkMuted)),
          ],
        ),
      ),
    );
  }
}
