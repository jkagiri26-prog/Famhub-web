/// ============================================================
/// MARKETPLACE — REPOSITORY IMPLEMENTATION
/// ============================================================
///
/// Implements the abstract MarketplaceRepository contract.
/// Bridge between domain layer and infrastructure data sources.
/// ============================================================
library;

import 'dart:typed_data';

import 'package:famhub_app/features/marketplace/domain/entities/listing.dart';
import 'package:famhub_app/features/marketplace/domain/entities/stock_item.dart';
import 'package:famhub_app/features/marketplace/domain/enums/listing_status.dart';
import 'package:famhub_app/features/marketplace/domain/models/buyer_order_item.dart';
import 'package:famhub_app/features/marketplace/domain/models/contact_unlock_payment.dart';
import 'package:famhub_app/features/marketplace/domain/models/listing_edit_changes.dart';
import 'package:famhub_app/features/marketplace/domain/models/listing_image_file.dart';
import 'package:famhub_app/features/marketplace/domain/models/listing_publication.dart';
import 'package:famhub_app/features/marketplace/domain/models/listing_specification.dart';
import 'package:famhub_app/features/marketplace/domain/models/marketplace_order.dart';
import 'package:famhub_app/features/marketplace/domain/repositories/marketplace_repository.dart';
import 'package:famhub_app/features/marketplace/domain/repositories/homepage_promoted_listings_repository.dart';
import 'package:famhub_app/features/marketplace/infrastructure/data_sources/marketplace_remote_data_source.dart';

/// Local mapper implementation for marketplace listing JSON payloads.
class ListingMapper {
  static Listing fromJson(Map<String, dynamic> json) {
    return Listing(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString(),
      pricePerUnit: (json['price_per_unit'] ?? 0).toDouble(),
      currency: json['currency']?.toString() ?? 'KES',
      images:
          (json['images'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      entityId: json['entity_id']?.toString() ?? '',
      variantId: json['variant_id']?.toString() ?? '',
      stockId: json['stock_id']?.toString(),
      unitId: json['unit_id']?.toString(),
      locationId: json['location_id']?.toString(),
      quantityOffered: (json['quantity_offered'] as num?)?.toDouble(),
      contactVisibility: json['contact_visibility']?.toString() ?? 'locked',
      isPromoted: json['is_promoted'] == true,
      promotedUntil: json['promoted_until'] != null
          ? DateTime.tryParse(json['promoted_until'].toString())
          : null,
      status: ListingStatus.values.firstWhere(
        (s) => s.value == json['status']?.toString(),
        orElse: () => ListingStatus.active,
      ),
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
      unitName: json['unit_name']?.toString(),
      locationName: json['location_name']?.toString(),
      locationShortName: json['location_short_name']?.toString(),
      sellerName: json['seller_name']?.toString(),
      sellerEntityName: json['seller_entity_name']?.toString(),
      sellerFirstName: json['seller_first_name']?.toString(),
      sellerIsProfileOwned: json['seller_is_profile_owned'] == true,
      sellerRating: (json['seller_rating'] as num?)?.toDouble(),
      itemName: json['item_name']?.toString(),
      variantName: json['variant_name']?.toString(),
      commodityCategory: json['commodity_category']?.toString(),
      itemCategory: json['item_category']?.toString(),
      itemDomain: json['item_domain']?.toString(),
      availableQuantity:
          (json['available_quantity'] as num?)?.toDouble() ??
          (json['quantity_offered'] as num?)?.toDouble() ??
          0,
      reservedQuantity: (json['reserved_quantity'] ?? 0).toDouble(),
    );
  }
}

/// Concrete implementation of [MarketplaceRepository].
///
/// Delegates data operations to [MarketplaceRemoteDataSource]
/// and maps raw data to domain entities via [ListingMapper].
class MarketplaceRepositoryImpl
    implements MarketplaceRepository, HomepagePromotedListingsRepository {
  final MarketplaceRemoteDataSource dataSource;

  MarketplaceRepositoryImpl(this.dataSource);

  /// Enrich a list of listings with public seller identity data.
  ///
  /// Seller identity is resolved through the controlled public listing-seller
  /// RPC in one batched call keyed by listing id. Referenced-data enrichment
  /// and the seller identity call are independent and run concurrently.
  Future<List<Listing>> _enrichWithSellerProfiles(
    List<Map<String, dynamic>> rawListings,
  ) async {
    final listingIds = <String>{};
    for (final raw in rawListings) {
      final listingId = raw['id']?.toString();
      if (listingId != null && listingId.isNotEmpty) listingIds.add(listingId);
    }

    await Future.wait([
      _enrichReferencedData(rawListings),
      if (listingIds.isNotEmpty) _stampSellerProfiles(rawListings, listingIds),
    ]);

    return [for (final raw in rawListings) ListingMapper.fromJson(raw)];
  }

  /// Stamp the public seller display fields onto raw listings.
  Future<void> _stampSellerProfiles(
    List<Map<String, dynamic>> rawListings,
    Set<String> listingIds,
  ) async {
    Map<String, Map<String, dynamic>> identities = const {};
    try {
      identities = await dataSource.fetchPublicSellerIdentitiesByListingIds(
        listingIds,
      );
    } catch (_) {
      // Silently continue without seller info
    }

    for (final raw in rawListings) {
      final listingId = raw['id']?.toString();
      if (listingId == null || listingId.isEmpty) continue;
      final identity = identities[listingId];
      if (identity != null) _stampPublicSellerIdentity(raw, identity);
    }
  }

  void _stampPublicSellerIdentity(
    Map<String, dynamic> raw,
    Map<String, dynamic> profile,
  ) {
    raw['seller_name'] = profile['seller_display_name']?.toString();
    raw['seller_entity_name'] = profile['seller_entity_name']?.toString();
    raw['seller_first_name'] = profile['seller_first_name']?.toString();
    raw['seller_is_profile_owned'] = profile['seller_is_profile_owned'] == true;
  }

  /// Enrich a single listing with public seller identity data.
  ///
  /// The referenced-data enrichment and the seller lookup are independent and
  /// run concurrently.
  Future<Listing> _enrichSingleSellerProfile(Map<String, dynamic> raw) async {
    final listingId = raw['id']?.toString();
    Future<void> stampSeller() async {
      if (listingId == null || listingId.isEmpty) return;
      try {
        final identity = await dataSource
            .fetchPublicSellerIdentitiesByListingIds({listingId});
        final seller = identity[listingId];
        if (seller != null) {
          _stampPublicSellerIdentity(raw, seller);
        }
      } catch (_) {
        // Silently continue without seller info
      }
    }

    await Future.wait([
      _enrichReferencedData([raw]),
      stampSeller(),
    ]);

    return ListingMapper.fromJson(raw);
  }

  /// Resolve all cross-schema referenced data (unit name, location name,
  /// stock quantities) in batched lookups and stamp the fields that
  /// [ListingMapper] reads (`unit_name`, `location_name`,
  /// `available_quantity`, `reserved_quantity`).
  ///
  /// This replaces every PostgREST FK embed on the listings query, which
  /// fails with "Could not find a relationship ... in the schema cache"
  /// when the PostgREST schema cache is stale for the cross-schema FKs.
  Future<void> _enrichReferencedData(
    List<Map<String, dynamic>> rawListings,
  ) async {
    final unitIds = <String>{};
    final locationIds = <String>{};
    final stockIds = <String>{};
    final variantIds = <String>{};

    for (final raw in rawListings) {
      final unitId = raw['unit_id']?.toString();
      final locationId = raw['location_id']?.toString();
      final stockId = raw['stock_id']?.toString();
      final variantId = raw['variant_id']?.toString();
      if (unitId != null && unitId.isNotEmpty) unitIds.add(unitId);
      if (locationId != null && locationId.isNotEmpty) {
        locationIds.add(locationId);
      }
      if (stockId != null && stockId.isNotEmpty) stockIds.add(stockId);
      if (variantId != null && variantId.isNotEmpty) variantIds.add(variantId);
    }

    if (unitIds.isEmpty &&
        locationIds.isEmpty &&
        stockIds.isEmpty &&
        variantIds.isEmpty) {
      return;
    }

    // Independent best-effort lookups — never fail the whole listing load.
    // They are independent of one another, so they run concurrently.
    Map<String, String> units = const {};
    Map<
      String,
      ({
        String name,
        String level1,
        String level2,
        String level3,
        String level4,
      })
    >
    locationHierarchies = const {};
    Map<String, ({double quantity, double reservedQuantity})> stock = const {};
    Map<
      String,
      ({
        String variantName,
        String itemName,
        String commodityCategory,
        String itemCategory,
        String itemDomain,
      })
    >
    taxonomy = const {};
    await Future.wait([
      () async {
        try {
          units = await dataSource.fetchUnitsByIds(unitIds);
        } catch (_) {}
      }(),
      () async {
        try {
          locationHierarchies = await dataSource.fetchLocationHierarchies(
            locationIds,
          );
        } catch (_) {}
      }(),
      () async {
        try {
          stock = await dataSource.fetchStockByIds(stockIds);
        } catch (_) {}
      }(),
      () async {
        try {
          taxonomy = await dataSource.fetchVariantTaxonomyByIds(variantIds);
        } catch (_) {}
      }(),
    ]);

    for (final raw in rawListings) {
      final unitId = raw['unit_id']?.toString();
      if (unitId != null && units.containsKey(unitId)) {
        raw['unit_name'] = units[unitId];
      }
      final locationId = raw['location_id']?.toString();
      final hierarchy = locationId == null
          ? null
          : locationHierarchies[locationId];
      if (hierarchy != null) {
        // Full path (country → ward) for details; compact ward + county for
        // cards. Fall back to the location's own name when no ancestors are
        // resolvable.
        final parts = [
          hierarchy.level1,
          hierarchy.level2,
          hierarchy.level3,
          hierarchy.level4,
        ].where((part) => part.isNotEmpty).toList();
        if (parts.isNotEmpty) {
          raw['location_name'] = parts.join(' · ');
        } else if (hierarchy.name.isNotEmpty) {
          raw['location_name'] = hierarchy.name;
        }
        final shortParts = [
          hierarchy.level4,
          hierarchy.level2,
        ].where((part) => part.isNotEmpty).toList();
        if (shortParts.isNotEmpty) {
          raw['location_short_name'] = shortParts.join(', ');
        }
      }
      final stockId = raw['stock_id']?.toString();
      if (stockId != null && stock.containsKey(stockId)) {
        raw['available_quantity'] = stock[stockId]!.quantity;
        raw['reserved_quantity'] = stock[stockId]!.reservedQuantity;
      }
      final variantId = raw['variant_id']?.toString();
      final variantTaxonomy = variantId == null ? null : taxonomy[variantId];
      if (variantTaxonomy != null) {
        raw['variant_name'] = variantTaxonomy.variantName;
        raw['item_name'] = variantTaxonomy.itemName;
        raw['commodity_category'] = variantTaxonomy.commodityCategory;
        raw['item_category'] = variantTaxonomy.itemCategory;
        raw['item_domain'] = variantTaxonomy.itemDomain;
      }
    }
  }

  @override
  Future<List<Listing>> fetchListings({
    String? category,
    String? searchQuery,
    String? sellerId,
    List<ListingStatus>? statusFilter,
  }) async {
    final statusValue = statusFilter?.map((s) => s.value).join(',');
    final data = await dataSource.fetchListings(
      category: category,
      searchQuery: searchQuery,
      sellerId: sellerId,
      statusFilter: statusValue,
    );
    return _enrichWithSellerProfiles(data);
  }

  @override
  Future<List<Listing>> fetchHomepagePromotedListings({int limit = 32}) async {
    final data = await dataSource.fetchHomepagePromotedListings(limit: limit);
    return _enrichWithSellerProfiles(data);
  }

  @override
  Future<List<ListingSpecification>> fetchListingSpecifications(
    String variantId,
  ) {
    return dataSource.fetchListingSpecifications(variantId);
  }

  @override
  Future<Listing?> fetchListingById(String id) async {
    final data = await dataSource.fetchListingById(id);
    if (data == null) return null;
    return _enrichSingleSellerProfile(data);
  }

  @override
  Future<Listing> createListing(Map<String, dynamic> payload) async {
    final data = await dataSource.createListing(payload);
    return ListingMapper.fromJson(data);
  }

  @override
  Future<Listing> updateListing(String id, Map<String, dynamic> payload) async {
    final data = await dataSource.updateListing(id, payload);
    return ListingMapper.fromJson(data);
  }

  @override
  Future<Listing> updateListingDetails({
    required String listingId,
    required ListingEditChanges changes,
  }) async {
    if (changes.isEmpty) {
      throw ArgumentError('No editable listing fields changed.');
    }

    final data = await dataSource.updateListingDetails(
      listingId: listingId,
      changes: changes,
    );

    if (data != null) return ListingMapper.fromJson(data);

    // The RPC succeeded without returning a row; reload the listing so the
    // caller always gets canonical, freshly-mapped state.
    final refreshed = await dataSource.fetchListingById(listingId);
    if (refreshed != null) return _enrichSingleSellerProfile(refreshed);
    throw Exception('Listing was updated but could not be reloaded.');
  }

  @override
  Future<Listing> setListingStatus({
    required String listingId,
    required ListingStatus status,
  }) async {
    if (status != ListingStatus.active && status != ListingStatus.inactive) {
      throw ArgumentError.value(
        status,
        'status',
        'Only active or inactive listing statuses are supported.',
      );
    }

    final data = await dataSource.setListingStatus(
      listingId: listingId,
      status: status.value,
    );

    if (data != null) return ListingMapper.fromJson(data);

    // The RPC succeeded without returning a row; reload the listing so the
    // caller always reflects the resulting backend state.
    final refreshed = await dataSource.fetchListingById(listingId);
    if (refreshed != null) return _enrichSingleSellerProfile(refreshed);
    throw Exception('Listing status was updated but could not be reloaded.');
  }

  @override
  Future<List<({String id, String name})>> searchLocations(String query) {
    return dataSource.searchLocations(query);
  }

  @override
  Future<Map<String, String>> fetchLocationNames(Set<String> locationIds) {
    return dataSource.fetchLocationsByIds(locationIds);
  }

  @override
  Future<void> archiveListing(String id) async {
    await dataSource.archiveListing(id);
  }

  @override
  Future<void> deleteListing(String id) async {
    await dataSource.deleteListing(id);
  }

  @override
  Future<Listing> publishListing(String id) async {
    final data = await dataSource.publishListing(id);
    return ListingMapper.fromJson(data);
  }

  @override
  Future<void> updateInventory({
    required String listingId,
    double? availableQuantity,
    double? reservedQuantity,
  }) async {
    await dataSource.updateInventory(
      listingId: listingId,
      availableQuantity: availableQuantity,
      reservedQuantity: reservedQuantity,
    );
  }

  @override
  Future<Map<String, dynamic>> getSellerStats(String sellerId) async {
    return dataSource.fetchSellerStats(sellerId);
  }

  @override
  Future<MarketplaceOrder> createListingOrder({
    required String listingId,
    required double quantity,
    required String idempotencyKey,
  }) async {
    final row = await dataSource.createListingOrder(
      listingId: listingId,
      quantity: quantity,
      idempotencyKey: idempotencyKey,
    );
    if (row == null) {
      throw Exception('Order creation returned no result.');
    }
    return MarketplaceOrder.fromJson(row);
  }

  @override
  Future<MarketplaceOrder?> fetchBuyerOrder(String orderId) async {
    final row = await dataSource.fetchBuyerOrder(orderId);
    return row == null ? null : MarketplaceOrder.fromJson(row);
  }

  @override
  Future<List<MarketplaceOrder>> fetchBuyerOrders() async {
    final rows = await dataSource.fetchBuyerOrders();
    return [for (final row in rows) MarketplaceOrder.fromJson(row)];
  }

  @override
  Future<List<BuyerOrderItem>> fetchBuyerOrderItems(String orderId) async {
    final rows = await dataSource.fetchBuyerOrderItems(orderId);
    return [for (final row in rows) BuyerOrderItem.fromJson(row)];
  }

  @override
  Future<MarketplaceOrder> cancelListingOrder({
    required String orderId,
    String? reason,
  }) async {
    final row = await dataSource.cancelListingOrder(
      orderId: orderId,
      reason: reason,
    );
    if (row == null) {
      throw Exception('Order cancellation returned no result.');
    }
    return MarketplaceOrder.fromJson(row);
  }

  @override
  Future<MarketplaceOrder> confirmListingOrderDelivery({
    required String orderId,
    String? reason,
  }) async {
    final row = await dataSource.confirmListingOrderDelivery(
      orderId: orderId,
      reason: reason,
    );
    if (row == null) {
      throw Exception('Delivery confirmation returned no result.');
    }
    return MarketplaceOrder.fromJson(row);
  }

  @override
  Future<ContactUnlockPayment> requestContactUnlockPayment({
    required String listingId,
    required String phone,
    required String idempotencyKey,
  }) async {
    final row = await dataSource.requestContactUnlockPayment(
      listingId: listingId,
      phone: phone,
      idempotencyKey: idempotencyKey,
    );
    if (row == null) {
      throw Exception('Contact-unlock payment request returned no result.');
    }
    final payment = ContactUnlockPayment.fromJson(row);
    if (!payment.isAlreadyUnlocked) {
      if (!payment.hasPaymentAttempt || payment.obligationId == null) {
        throw Exception('Contact-unlock payment attempt is incomplete.');
      }
      await dataSource.initiateContactUnlockMpesa(
        paymentAttemptId: payment.paymentAttemptId ?? '',
        obligationId: payment.obligationId ?? '',
        phone: phone,
        amount: payment.amount,
        currency: payment.currency,
      );
    }
    return payment;
  }

  @override
  Future<ContactUnlockStatus?> fetchContactUnlockStatus(
    String listingId,
  ) async {
    final row = await dataSource.fetchContactUnlockStatus(listingId);
    return row == null ? null : ContactUnlockStatus.fromJson(row);
  }

  @override
  Future<SellerContact> fetchSellerContactForUnlock(String listingId) async {
    final row = await dataSource.fetchSellerContactForUnlock(listingId);
    if (row == null) {
      throw Exception('Seller contact is not available for this unlock.');
    }
    return SellerContact.fromJson(row);
  }

  // ──────────────────────────────────────────────────────────
  // MANAGED-STOCK PUBLISHING (PHASE 1)
  // ──────────────────────────────────────────────────────────

  /// Resolve display names for stock rows in batched lookups (no
  /// cross-schema PostgREST embeds) and build [StockItem] entities.
  Future<List<StockItem>> _buildStockItems(
    List<Map<String, dynamic>> rawRows,
  ) async {
    if (rawRows.isEmpty) return const [];

    final variantIds = <String>{};
    final itemIds = <String>{};
    final unitIds = <String>{};
    final locationIds = <String>{};

    for (final raw in rawRows) {
      final variantId = raw['variant_id']?.toString();
      final productId = raw['product_id']?.toString();
      final unitId = raw['unit_id']?.toString();
      final locationId = raw['location_id']?.toString();
      if (variantId != null && variantId.isNotEmpty) variantIds.add(variantId);
      if (productId != null && productId.isNotEmpty) itemIds.add(productId);
      if (unitId != null && unitId.isNotEmpty) unitIds.add(unitId);
      if (locationId != null && locationId.isNotEmpty) {
        locationIds.add(locationId);
      }
    }

    // Independent best-effort lookups — never fail the stock load.
    Map<String, String> variants = const {};
    Map<String, String> items = const {};
    Map<String, String> units = const {};
    Map<
      String,
      ({
        String name,
        String level1,
        String level2,
        String level3,
        String level4,
      })
    >
    locationHierarchies = const {};
    try {
      variants = await dataSource.fetchVariantsByIds(variantIds);
    } catch (_) {}
    try {
      items = await dataSource.fetchItemsByIds(itemIds);
    } catch (_) {}
    try {
      units = await dataSource.fetchUnitsByIds(unitIds);
    } catch (_) {}
    try {
      locationHierarchies = await dataSource.fetchLocationHierarchies(
        locationIds,
      );
    } catch (_) {}

    final result = <StockItem>[];
    for (final raw in rawRows) {
      final variantId = raw['variant_id']?.toString();
      final productId = raw['product_id']?.toString();
      final unitId = raw['unit_id']?.toString();
      final locationId = raw['location_id']?.toString();

      // Product/variant display name: prefer the product (item) name and
      // fall back to the variant name when the product is not linked.
      final productName = (productId != null && items.containsKey(productId))
          ? items[productId]
          : (variantId != null && variants.containsKey(variantId))
          ? variants[variantId]
          : null;

      final stock = StockItem(
        id: raw['id']?.toString() ?? '',
        entityId: raw['entity_id']?.toString() ?? '',
        variantId: variantId,
        productName: productName,
        unitId: unitId,
        unitName: unitId != null && units.containsKey(unitId)
            ? units[unitId]
            : null,
        locationId: locationId,
        locationName: locationId != null
            ? locationHierarchies[locationId]?.name
            : null,
        quantity: (raw['quantity'] as num?)?.toDouble() ?? 0,
        reservedQuantity: (raw['reserved_quantity'] as num?)?.toDouble() ?? 0,
      );

      // Only "eligible" managed stock can be listed.
      if (stock.isEligible) result.add(stock);
    }
    return result;
  }

  @override
  Future<List<StockItem>> fetchEligibleStock({
    String? searchQuery,
    String? entityId,
  }) async {
    final rows = await dataSource.fetchManagedStock(entityId: entityId);
    var stock = await _buildStockItems(rows);

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = searchQuery.trim().toLowerCase();
      stock = stock
          .where(
            (s) =>
                s.displayName.toLowerCase().contains(q) ||
                s.displayUnit.toLowerCase().contains(q) ||
                s.displayLocation.toLowerCase().contains(q),
          )
          .toList();
    }
    return stock;
  }

  @override
  Future<StockItem?> fetchStockById(String stockId) async {
    final row = await dataSource.fetchManagedStockById(stockId);
    if (row == null) return null;
    final items = await _buildStockItems([row]);
    return items.isEmpty ? null : items.first;
  }

  @override
  Future<Listing> publishListingFromStock({
    required String stockId,
    required double pricePerUnit,
    String? title,
    String? description,
    required List<String> images,
  }) async {
    final data = await dataSource.publishListingFromStock(
      stockId: stockId,
      pricePerUnit: pricePerUnit,
      title: title,
      description: description,
      images: images,
    );
    if (data == null) {
      // The RPC succeeded but returned nothing; build a minimal listing
      // so callers can acknowledge the publication.
      return Listing(
        id: '',
        title: (title != null && title.trim().isNotEmpty)
            ? title.trim()
            : 'Published listing',
        description: description,
        pricePerUnit: pricePerUnit,
        currency: 'KES',
        images: List<String>.from(images),
        entityId: '',
        variantId: '',
        stockId: stockId,
        status: ListingStatus.active,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
    }
    return ListingMapper.fromJson(data);
  }

  @override
  Future<ListingPublicationReport> publishListingFromStockWithImages({
    required String stockId,
    required double pricePerUnit,
    String? title,
    String? description,
    List<SelectedListingImage> images = const [],
  }) async {
    // STEP 1 — Publish the listing with an empty images array. The listing is
    // created first so the hardened media flow can attach to its real id.
    final listing = await publishListingFromStock(
      stockId: stockId,
      pricePerUnit: pricePerUnit,
      title: title,
      description: description,
      images: const <String>[],
    );

    var listingId = listing.id;

    // STEP 2 — Resolve the newly-created listing id when the RPC returned no
    // row (best-effort recovery from the refreshed listings feed).
    if (listingId.isEmpty && images.isNotEmpty) {
      listingId = await _recoverListingIdByStock(stockId) ?? '';
    }

    if (listingId.isEmpty && images.isNotEmpty) {
      return ListingPublicationReport(
        listing: listing,
        uploadedCount: 0,
        failedCount: images.length,
        failures: const [
          'Listing was created but its identifier could not be confirmed, '
              'so no photos were attached.',
        ],
      );
    }

    // STEP 3 — Upload each selected photo against the created listing. The
    // backend attaches media to listing.images; the client never writes it.
    final failures = <String>[];
    var uploadedCount = 0;
    for (var i = 0; i < images.length; i++) {
      final image = images[i];
      try {
        await dataSource.uploadListingMedia(
          bytes: image.bytes,
          fileName: image.fileName,
          listingId: listingId,
        );
        uploadedCount++;
      } catch (e) {
        failures.add(
          'Photo ${i + 1} could not be uploaded: ${_friendlyMediaError(e)}',
        );
      }
    }

    final publishedListing = listingId.isNotEmpty && listing.id != listingId
        ? listing.copyWith(id: listingId)
        : listing;

    return ListingPublicationReport(
      listing: publishedListing,
      uploadedCount: uploadedCount,
      failedCount: images.length - uploadedCount,
      failures: failures,
    );
  }

  @override
  Future<void> uploadListingImage({
    required Uint8List bytes,
    required String fileName,
    required String listingId,
  }) async {
    await dataSource.uploadListingMedia(
      bytes: bytes,
      fileName: fileName,
      listingId: listingId,
    );
  }

  @override
  Future<List<String>> fetchListingImageUrls(String listingId) async {
    return dataSource.fetchListingMediaUrls(listingId);
  }

  @override
  Future<List<ListingImageFile>> fetchListingImageFiles(
    String listingId,
  ) async {
    final entries = await dataSource.fetchListingMediaEntries(listingId);
    return [
      for (final entry in entries)
        if (entry['id'] != null && entry['url'] != null)
          ListingImageFile(id: entry['id']!, url: entry['url']!),
    ];
  }

  @override
  Future<void> deleteListingImage(String fileId) async {
    await dataSource.deleteListingMedia(fileId);
  }

  /// Best-effort lookup of the listing id published for [stockId] using the
  /// canonical listings feed (newest first). Only used when the publish RPC
  /// returns no row.
  Future<String?> _recoverListingIdByStock(String stockId) async {
    try {
      final rows = await dataSource.fetchListings();
      for (final row in rows) {
        if (row['stock_id']?.toString() == stockId) {
          return row['id']?.toString();
        }
      }
    } catch (_) {
      // Recovery is best-effort; callers surface the report instead.
    }
    return null;
  }

  String _friendlyMediaError(Object e) {
    final text = e.toString();
    final lower = text.toLowerCase();
    if (lower.contains('session has expired') ||
        lower.contains('sign in') ||
        lower.contains('authentication')) {
      return 'your session has expired';
    }
    if (lower.contains('too large') ||
        lower.contains('2 mb') ||
        lower.contains('exceeds')) {
      return 'the file is too large';
    }
    if (lower.contains('format') ||
        lower.contains('unsupported') ||
        lower.contains('webp') ||
        lower.contains('read')) {
      return 'the file format is not supported';
    }
    if (lower.contains('socket') ||
        lower.contains('connection') ||
        lower.contains('network') ||
        lower.contains('timeout')) {
      return 'check your connection and try again';
    }
    final cleaned = text.startsWith('Exception: ')
        ? text.substring('Exception: '.length)
        : text;
    return cleaned.isEmpty ? 'please try again' : cleaned;
  }
}
