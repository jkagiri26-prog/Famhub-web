import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:famhub_app/core/context_engine/providers/context_provider.dart';
import 'package:famhub_app/core/router/route_names.dart';
import 'package:famhub_app/core/session/session_provider.dart';
import 'package:famhub_app/core/theme/module_theme.dart';

import 'package:famhub_app/shared/layouts/responsive_wrappers_widget.dart';
import 'package:famhub_app/shared/widgets/headers/module_header_widget.dart';
import 'package:famhub_app/shared/widgets/states/loading_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/empty_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/error_state_widget.dart';

import '../widgets/marketplace_filter_tabs_widget.dart';
import '../widgets/listing_tile.dart';
import '../widgets/promoted_listings_carousel.dart';
import '../../application/providers/marketplace_provider.dart';
import '../../application/providers/market_prices_provider.dart';
import '../../domain/entities/listing.dart';
import 'create_listing_page.dart';
import 'stock_selection_page.dart';
import 'market_prices_page.dart';

/// Inventory is optional. The seller explicitly chooses between a
/// standalone Marketplace offer and an existing managed-stock record.
///
/// Shared by the Marketplace page and the Home quick action so both entry
/// points use the same listing flow.
void openMarketplaceListingCreation(
  BuildContext context, {
  String? sellerEntityId,
}) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.storefront_outlined),
            title: const Text('List a product'),
            subtitle: const Text(
              'Advertise the quantity you are offering without managing '
              'stock.',
            ),
            onTap: () {
              Navigator.of(sheetContext).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      CreateListingPage(initialSellerEntityId: sellerEntityId),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: const Text('List from existing inventory'),
            subtitle: const Text(
              'Use a stock record you already manage as inventory.',
            ),
            onTap: () {
              Navigator.of(sheetContext).pop();
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const StockSelectionPage()),
              );
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class MarketplacePage extends ConsumerStatefulWidget {
  const MarketplacePage({super.key});

  @override
  ConsumerState<MarketplacePage> createState() => _MarketplacePageState();
}

class _MarketplacePageState extends ConsumerState<MarketplacePage> {
  final _searchController = TextEditingController();
  String _activeTab = 'ALL';
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    // Reuse the cached feed when returning to Marketplace; refetch only when
    // the cache is missing or stale. Real listing mutations already refresh
    // the provider (create/update/archive/publish + workflow events), so this
    // does not make newly published/archived listings linger indefinitely.
    if (ref.read(marketplaceFeedMetaProvider).isStale) {
      ref.invalidate(marketplaceProvider);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listingsAsync = ref.watch(marketplaceProvider);

    return ModuleAccentScope(
      accent: ModuleAccents.marketplace,
      child: ResponsiveWrapper(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // The page title and account actions scroll away; search and
            // category tabs remain pinned for quick filtering while browsing.
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Marketplace',
                                style: TextStyle(
                                  fontSize: 20,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Buy & Sell — Inputs, Livestock, Produce',
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 1.1,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(
                            width: 38,
                            height: 38,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => openMarketplaceListingCreation(
                            context,
                            sellerEntityId: ref.read(contextProvider).entityId,
                          ),
                          icon: Icon(
                            Icons.add_circle_outline,
                            color: Theme.of(context).colorScheme.primary,
                            size: 25,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (ref.watch(isAuthenticatedProvider))
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        _MarketPricesEntry(),
                        const SizedBox(width: 2),
                        TextButton.icon(
                          onPressed: () =>
                              context.push(AppRoutes.marketplaceOrders),
                          icon: const Icon(Icons.receipt_long_outlined, size: 17),
                          label: const Text('My Orders'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                        ),
                      ],
                    )
                  else
                    Align(
                      alignment: Alignment.centerRight,
                      child: _MarketPricesEntry(),
                    ),
                  const SizedBox(height: 3),
                ],
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _MarketplaceStickyControlsDelegate(
                child: Container(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  padding: const EdgeInsets.only(top: 4, bottom: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Search listings...',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: Theme.of(context).colorScheme.surfaceVariant,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 10),
                          isDense: true,
                        ),
                        onChanged: (value) {
                          setState(() => _searchQuery = value);
                        },
                      ),
                      const SizedBox(height: 5),
                      MarketplaceFilterTabsWidget(
                        activeTab: _activeTab,
                        onChanged: (value) {
                          setState(() => _activeTab = value);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            ...listingsAsync.when(
              loading: () => [
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: LoadingStateWidget(
                    message: 'Loading listings...',
                  ),
                ),
              ],
              error: (e, _) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorStateWidget(
                    title: 'Failed to Load',
                    message: 'Could not load marketplace listings.',
                    retryLabel: 'Retry',
                    onRetry: () => ref.invalidate(marketplaceProvider),
                    detailedError: e.toString(),
                  ),
                ),
              ],
              data: (listings) {
                final filtered = _filterListings(
                  listings,
                  _activeTab,
                  _searchQuery,
                );

                if (filtered.isEmpty) {
                  return [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyStateWidget(
                        icon: _searchQuery.isNotEmpty
                            ? Icons.search_off
                            : Icons.store_outlined,
                        title: _searchQuery.isNotEmpty
                            ? 'No Results'
                            : 'No Listings Yet',
                        subtitle: _searchQuery.isNotEmpty
                            ? 'Try a different search term or clear filters.'
                            : 'Create your first listing to start selling.',
                        actionLabel:
                            _searchQuery.isNotEmpty ? 'Clear Search' : null,
                        onAction: _searchQuery.isNotEmpty
                            ? () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              }
                            : null,
                      ),
                    ),
                  ];
                }

                const categories = [
                  'Livestock',
                  'Equipment',
                  'Crops',
                  'Inputs',
                  'Other',
                ];

                return [
                  SliverToBoxAdapter(
                    child: _buildShelf(
                      context,
                      'Promoted',
                      filtered.where((l) => l.isPromoted).toList(),
                      promoted: true,
                    ),
                  ),
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final category = categories[index];
                        return _buildShelf(
                          context,
                          category,
                          filtered
                              .where(
                                (listing) =>
                                    _listingCategory(listing) == category,
                              )
                              .toList(),
                        );
                      },
                      childCount: categories.length,
                    ),
                  ),
                  const SliverToBoxAdapter(
                    child: SizedBox(height: 20),
                  ),
                ];
              },
            ),
          ],
        ),
      ),
    );
  }

  List<Listing> _filterListings(
    List<Listing> listings,
    String tab,
    String query,
  ) {
    var result = listings;

    if (tab != 'ALL') {
      result = result
          .where((listing) => _listingCategory(listing).toUpperCase() == tab)
          .toList();
    }

    if (query.isNotEmpty) {
      final q = query.toLowerCase();
      result = result
          .where(
            (l) =>
                l.title.toLowerCase().contains(q) ||
                (l.description?.toLowerCase().contains(q) ?? false) ||
                (l.locationName?.toLowerCase().contains(q) ?? false) ||
                (l.sellerName?.toLowerCase().contains(q) ?? false),
          )
          .toList();
    }

    return result;
  }

  /// Groups a listing into the Marketplace shelf/tab taxonomy.
  ///
  /// Priority:
  ///   1. The canonical commodity category (`core.commodities.category`,
  ///      resolved variant → item → commodity).
  ///   2. The admin taxonomy: the item's `core.domains.name`
  ///      (crop / livestock / …) then `core.categories.name`.
  ///   3. Keyword intent from item/variant/title/description for taxonomy
  ///      rows that are missing or generic ("other").
  ///   4. The unit of measure — only as a last resort, because it cannot
  ///      distinguish produce from inputs (milk and pesticide are both sold
  ///      per litre).
  String _listingCategory(Listing listing) {
    final canonical = _categoryFromCommodity(listing.commodityCategory);
    if (canonical != null) return canonical;

    final domain = _categoryFromCommodity(listing.itemDomain);
    if (domain != null) return domain;

    final category = _categoryFromCommodity(listing.itemCategory);
    if (category != null) return category;

    final intent = _categoryFromKeywords(listing);
    if (intent != null) return intent;

    return _categoryFromUnit(listing.unitName);
  }

  static const List<String> _inputHints = [
    'fertilizer',
    'fertiliser',
    'dap',
    'npk',
    'urea',
    'seed',
    'seeds',
    'pesticide',
    'herbicide',
    'fungicide',
    'insecticide',
    'nematicide',
    'agrochemical',
    'vaccine',
    'veterinary',
    'dewormer',
    'acaricide',
    'feed',
    'animal feed',
    'poultry feed',
    'livestock feed',
    'fish feed',
    'feed supplement',
    'chemical',
    'drug',
  ];

  static const List<String> _equipmentHints = [
    'tractor',
    'plough',
    'plow',
    'harrow',
    'sprayer',
    'pump',
    'trailer',
    'mill',
    'chaff cutter',
    'chaffcutter',
    'machine',
    'machinery',
    'implement',
    'tool',
    'greenhouse',
    'irrigation kit',
    'wheelbarrow',
    'water tank',
    'incubator',
  ];

  static const List<String> _livestockHints = [
    'cattle',
    'cow',
    'bull',
    'heifer',
    'calf',
    'goat',
    'sheep',
    'ram',
    'ewe',
    'pig',
    'boar',
    'sow',
    'chicken',
    'hen',
    'cock',
    'rooster',
    'poultry',
    'duck',
    'turkey',
    'rabbit',
    'donkey',
    'camel',
    'bee',
    'bees',
    'fish',
    'tilapia',
    'catfish',
    'salmon',
    'trout',
    'bird',
    'birds',
    'chick',
    'kienyeji',
    'broiler',
    'layer',
    'cockerel',
    'pullet',
    'bantam',
    'guinea fowl',
    'quail',
    'goose',
    'geese',
    'dove',
    'milk',
    'cheese',
    'butter',
    'ghee',
    'yogurt',
    'yoghurt',
    'egg',
    'honey',
    'beef',
    'mutton',
    'pork',
    'meat',
    'steak',
  ];

  static const List<String> _cropHints = [
    'maize',
    'corn',
    'bean',
    'beans',
    'rice',
    'wheat',
    'millet',
    'sorghum',
    'barley',
    'potato',
    'tomato',
    'onion',
    'cabbage',
    'kale',
    'sukuma',
    'spinach',
    'carrot',
    'banana',
    'mango',
    'avocado',
    'orange',
    'pineapple',
    'coffee',
    'tea',
    'sugarcane',
    'groundnut',
    'simsim',
    'soy',
    'soya',
    'cowpea',
    'cotton',
    'tobacco',
    'flower',
    'seedling',
    'fruit',
    'vegetable',
    'cassava',
    'yam',
    'arrowroot',
    'peas',
    'lentil',
    'chickpea',
    'ginger',
    'garlic',
    'chilli',
    'pepper',
    'cucumber',
    'watermelon',
    'pumpkin',
    'passion',
    'strawberry',
    'macadamia',
    'cashew',
    'coconut',
    'eggplant',
    'grape',
    'grapes',
  ];

  /// Word-aware keyword match (`seed` matches "seeds" but not "seedless").
  bool _matchesAny(String haystack, List<String> needles) {
    for (final needle in needles) {
      final pattern = RegExp(
        '(^|[^a-z0-9])${RegExp.escape(needle)}(s|es)?([^a-z0-9]|\$)',
      );
      if (pattern.hasMatch(haystack)) return true;
    }
    return false;
  }

  /// Maps the canonical commodity category to a shelf, or null when the
  /// category is absent/generic so keyword intent can refine it.
  String? _categoryFromCommodity(String? raw) {
    final value = raw?.trim().toLowerCase() ?? '';
    if (value.isEmpty) return null;
    switch (value) {
      case 'crop':
      case 'crops':
        return 'Crops';
      case 'livestock':
      case 'animal':
      case 'animals':
      case 'poultry':
      case 'dairy':
      case 'fish':
      case 'honey':
        return 'Livestock';
      case 'input':
      case 'inputs':
      case 'seed':
      case 'seeds':
        return 'Inputs';
      case 'equipment':
      case 'machinery':
        return 'Equipment';
      case 'other':
        return null;
    }
    if (_matchesAny(value, _inputHints) || value.contains('input')) {
      return 'Inputs';
    }
    if (_matchesAny(value, _equipmentHints) ||
        value.contains('equipment') ||
        value.contains('machin')) {
      return 'Equipment';
    }
    if (value.contains('livestock') ||
        value.contains('animal') ||
        value.contains('poultry') ||
        value.contains('dairy') ||
        value.contains('fish') ||
        value.contains('aquacultur') ||
        value.contains('apicultur') ||
        value.contains('honey')) {
      return 'Livestock';
    }
    if (value.contains('crop') ||
        value.contains('produce') ||
        value.contains('grain') ||
        value.contains('cereal') ||
        value.contains('horticult') ||
        value.contains('vegetable') ||
        value.contains('fruit') ||
        value.contains('legume') ||
        value.contains('tuber')) {
      return 'Crops';
    }
    return null;
  }

  /// Keyword intent from the seller-chosen item/variant plus the title.
  String? _categoryFromKeywords(Listing listing) {
    final haystack = [
      listing.itemName ?? '',
      listing.variantName ?? '',
      listing.title,
    ].join(' ').toLowerCase();

    if (_matchesAny(haystack, _inputHints)) return 'Inputs';
    if (_matchesAny(haystack, _equipmentHints)) return 'Equipment';
    if (_matchesAny(haystack, _livestockHints)) return 'Livestock';
    if (_matchesAny(haystack, _cropHints)) return 'Crops';

    final description = listing.description?.toLowerCase() ?? '';
    if (description.isNotEmpty) {
      if (_matchesAny(description, _inputHints)) return 'Inputs';
      if (_matchesAny(description, _equipmentHints)) return 'Equipment';
    }
    return null;
  }

  String _categoryFromUnit(String? rawUnit) {
    final unit = (rawUnit ?? '').toLowerCase().trim();
    if (unit == 'head' || unit == 'animal' || unit == 'livestock') {
      return 'Livestock';
    }
    if (unit == 'unit' || unit == 'hour' || unit == 'day') {
      return 'Equipment';
    }
    if (unit == 'kg' || unit == 'tonne' || unit == 'bag') return 'Crops';
    return 'Other';
  }

  Widget _buildShelf(
    BuildContext context,
    String title,
    List<Listing> listings, {
    bool promoted = false,
  }) {
    if (listings.isEmpty) return const SizedBox.shrink();

    if (promoted) {
      return Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(() => _activeTab = 'ALL'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  child: const Text('See all ›'),
                ),
              ],
            ),
            PromotedListingsCarousel(listings: listings, compact: false),
          ],
        ),
      );
    }

    final rows = <Widget>[];
    // Card width mirrors the responsive shelf sizing below. The shelf height
    // is derived from the card's image area + compact details block so the
    // horizontal viewport does not force taller cards (which would leave an
    // empty band under the details).
    final bool compact = MediaQuery.sizeOf(context).width < 420;
    final double cardWidth = compact ? 142.0 : 176.0;
    final double imageHeight = (cardWidth / 1.35).clamp(108.0, 152.0);
    final double shelfHeight = imageHeight + 74;
    for (var start = 0; start < listings.length && start < 16; start += 8) {
      final end = start + 8 < listings.length ? start + 8 : listings.length;
      rows.add(
        SizedBox(
          height: shelfHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: end - start,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) => SizedBox(
              width: cardWidth,
              child: ListingTile(listing: listings[start + index]),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() {
                  _activeTab = promoted ? 'ALL' : title.toUpperCase();
                }),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: const Text('See all ›'),
              ),
            ],
          ),
          ...rows,
        ],
      ),
    );
  }
}

class _MarketplaceStickyControlsDelegate
    extends SliverPersistentHeaderDelegate {
  const _MarketplaceStickyControlsDelegate({required this.child});

  final Widget child;

  @override
  double get minExtent => 95;

  @override
  double get maxExtent => 95;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => child;

  @override
  bool shouldRebuild(_MarketplaceStickyControlsDelegate oldDelegate) =>
      oldDelegate.child != child;
}

/// ============================================================
/// MARKET PRICES ENTRY (gate + navigation)
/// ============================================================
///
/// A compact text-link entry point into Market Prices, rendered only
/// when the `marketplace.market_prices` feature flag is enabled.
/// ============================================================
class _MarketPricesEntry extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final featureAsync = ref.watch(marketPricesFeatureEnabledProvider);

    return featureAsync.maybeWhen(
      data: (enabled) {
        if (!enabled) return const SizedBox.shrink();
        return TextButton.icon(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const MarketPricesPage()),
            );
          },
          icon: const Icon(Icons.insights_outlined, size: 17),
          label: const Text('Market prices'),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}
