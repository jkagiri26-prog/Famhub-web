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
import '../widgets/featured_listing_carousel.dart';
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
  String _sortOrder = 'newest';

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),

            ModuleHeaderWidget(
              title: 'Marketplace',
              subtitle: 'Buy & Sell — Inputs, Livestock, Produce',
              trailingIcon: Icons.add_circle_outline,
              onTrailingTap: () => openMarketplaceListingCreation(
                context,
                sellerEntityId: ref.read(contextProvider).entityId,
              ),
            ),

            if (ref.watch(isAuthenticatedProvider)) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => context.push(AppRoutes.marketplaceOrders),
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: const Text('My Orders'),
                ),
              ),
            ],

            const SizedBox(height: 12),

            // ── Market Prices entry (gated by marketplace.market_prices) ──
            _MarketPricesEntry(),

            const SizedBox(height: 12),

            // Search bar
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
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onChanged: (value) {
                setState(() => _searchQuery = value);
              },
            ),

            const SizedBox(height: 12),

            MarketplaceFilterTabsWidget(
              activeTab: _activeTab,
              onChanged: (value) {
                setState(() => _activeTab = value);
              },
            ),
            const SizedBox(height: 12),

            Expanded(
              child: listingsAsync.when(
                loading: () =>
                    const LoadingStateWidget(message: 'Loading listings...'),
                error: (e, _) => ErrorStateWidget(
                  title: 'Failed to Load',
                  message: 'Could not load marketplace listings.',
                  retryLabel: 'Retry',
                  onRetry: () => ref.invalidate(marketplaceProvider),
                  detailedError: e.toString(),
                ),
                data: (listings) {
                  final filtered = _filterListings(
                    listings,
                    _activeTab,
                    _searchQuery,
                  );
                  // Featured listings are promoted across every category.
                  // Category tabs affect the ordinary shelves, not this rail.
                  final featured = _sortListings(
                    _filterListings(listings, 'ALL', _searchQuery)
                        .where((listing) => listing.isPromoted)
                        .toList(),
                    _sortOrder,
                  );

                  if (filtered.isEmpty && featured.isEmpty) {
                    final hasSearch = _searchQuery.trim().isNotEmpty;
                    final hasCategoryFilter = _activeTab != 'ALL';
                    final hasFilters = hasSearch || hasCategoryFilter;

                    return EmptyStateWidget(
                      icon: hasSearch
                          ? Icons.search_off
                          : Icons.store_outlined,
                      title: hasSearch
                          ? 'No Results'
                          : hasCategoryFilter
                              ? 'No $_activeTab Listings'
                              : 'No Listings Yet',
                      subtitle: hasSearch
                          ? 'Try another search term or clear your filters.'
                          : hasCategoryFilter
                              ? 'There are no listings in this category yet.'
                              : 'Create your first listing to start selling.',
                      actionLabel: hasFilters ? 'Clear Filters' : null,
                      onAction: hasFilters
                          ? () {
                              _searchController.clear();
                              setState(() {
                                _searchQuery = '';
                                _activeTab = 'ALL';
                              });
                            }
                          : null,
                    );
                  }

                  final sorted = _sortListings(filtered, _sortOrder);

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${sorted.length} ${sorted.length == 1 ? 'listing' : 'listings'}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ),
                            Text(
                              'Sort',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(width: 8),
                            DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _sortOrder,
                                isDense: true,
                                borderRadius: BorderRadius.circular(12),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'newest',
                                    child: Text('Newest'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'price_low',
                                    child: Text('Price: low to high'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'price_high',
                                    child: Text('Price: high to low'),
                                  ),
                                ],
                                onChanged: (value) {
                                  if (value == null) return;
                                  setState(() => _sortOrder = value);
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.only(bottom: 24),
                          children: [
                            if (featured.isNotEmpty)
                              FeaturedListingCarousel(listings: featured),
                            if (sorted.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 20),
                                child: EmptyStateWidget(
                                  icon: Icons.filter_alt_off_outlined,
                                  title: 'No Listings in This View',
                                  subtitle:
                                      'Try another category or clear your search.',
                                ),
                              ),
                            for (final category in const [
                              'Livestock',
                              'Equipment',
                              'Crops',
                              'Inputs',
                              'Other',
                            ])
                              _buildShelf(
                                context,
                                category,
                                sorted
                                    .where(
                                      (listing) =>
                                          !listing.isPromoted &&
                                          _listingCategory(listing) == category,
                                    )
                                    .toList(),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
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

    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isNotEmpty) {
      result = result
          .where(
            (listing) =>
                listing.title.toLowerCase().contains(normalizedQuery) ||
                (listing.itemName?.toLowerCase().contains(normalizedQuery) ??
                    false) ||
                (listing.variantName?.toLowerCase().contains(normalizedQuery) ??
                    false) ||
                (listing.description?.toLowerCase().contains(normalizedQuery) ??
                    false) ||
                (listing.locationName?.toLowerCase().contains(normalizedQuery) ??
                    false) ||
                (listing.locationShortName?.toLowerCase().contains(
                      normalizedQuery,
                    ) ??
                    false) ||
                (listing.sellerName?.toLowerCase().contains(normalizedQuery) ??
                    false),
          )
          .toList();
    }

    return result;
  }

  List<Listing> _sortListings(List<Listing> listings, String sortOrder) {
    final sorted = List<Listing>.of(listings);

    sorted.sort((a, b) {
      final comparison = switch (sortOrder) {
        'price_low' => a.pricePerUnit.compareTo(b.pricePerUnit),
        'price_high' => b.pricePerUnit.compareTo(a.pricePerUnit),
        _ => b.createdAt.compareTo(a.createdAt),
      };

      if (comparison != 0) return comparison;
      return b.createdAt.compareTo(a.createdAt);
    });

    return sorted;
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
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = start; i < end; i++) ...[
                  if (i > start) const SizedBox(width: 12),
                  SizedBox(
                    width: cardWidth,
                    child: ListingTile(listing: listings[i]),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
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

/// ============================================================
/// MARKET PRICES ENTRY (gate + navigation)
/// ============================================================
///
/// A compact entry point into Market Prices, rendered only when the
/// `marketplace.market_prices` feature flag is enabled.
/// ============================================================
class _MarketPricesEntry extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final featureAsync = ref.watch(marketPricesFeatureEnabledProvider);

    return featureAsync.maybeWhen(
      data: (enabled) {
        if (!enabled) return const SizedBox.shrink();
        final theme = Theme.of(context);
        return Material(
          color: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const MarketPricesPage()),
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.insights_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Market Prices',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Verified market intelligence by county, ward and market',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}
