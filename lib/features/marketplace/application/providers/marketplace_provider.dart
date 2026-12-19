import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/core/context_engine/providers/context_provider.dart';
import 'package:famhub_app/core/services/media/signed_url_refresh.dart';
import '../../domain/entities/listing.dart';
import '../../domain/entities/stock_item.dart';
import '../../domain/enums/listing_status.dart';
import '../../domain/models/buyer_order_item.dart';
import '../../domain/models/contact_unlock_payment.dart';
import '../../domain/models/listing_edit_changes.dart';
import '../../domain/models/listing_edit_images_state.dart';
import '../../domain/models/listing_image_file.dart';
import '../../domain/models/listing_publication.dart';
import '../../domain/models/listing_specification.dart';
import '../../domain/models/marketplace_order.dart';
import '../../domain/repositories/marketplace_repository.dart';
import '../../infrastructure/data_sources/marketplace_remote_data_source.dart';
import '../../infrastructure/repositories/marketplace_repository_impl.dart';

/// ============================================================
/// DATA SOURCE LAYER
/// ============================================================
final marketplaceRemoteDataSourceProvider =
    Provider<MarketplaceRemoteDataSource>((ref) {
      return MarketplaceRemoteDataSource();
    });

/// ============================================================
/// REPOSITORY LAYER
/// ============================================================
final marketplaceRepositoryProvider = Provider<MarketplaceRepository>((ref) {
  final dataSource = ref.watch(marketplaceRemoteDataSourceProvider);
  return MarketplaceRepositoryImpl(dataSource);
});

/// ============================================================
/// MARKETPLACE FEED FRESHNESS (CACHE BOOKKEEPING)
/// ============================================================
///
/// Tracks when the feed was last loaded successfully so the page can reuse
/// the cached feed when returning to Marketplace and only refetch when that
/// cache is stale. This is bookkeeping only — the feed itself stays owned by
/// [marketplaceProvider] (no second cache).
class MarketplaceFeedMeta {
  /// How long a loaded feed may be reused before the next open refetches it.
  static const Duration staleAfter = Duration(minutes: 5);

  /// Last successful feed load time (null when never loaded this session).
  DateTime? lastLoadedAt;

  /// True when there is no cached feed or it is older than [staleAfter].
  bool get isStale {
    final loadedAt = lastLoadedAt;
    if (loadedAt == null) return true;
    return DateTime.now().difference(loadedAt) >= staleAfter;
  }
}

final marketplaceFeedMetaProvider = Provider<MarketplaceFeedMeta>((ref) {
  return MarketplaceFeedMeta();
});

/// ============================================================
/// MARKETPLACE CONTROLLER (ASYNC NOTIFIER)
/// ============================================================
final marketplaceProvider =
    AsyncNotifierProvider<MarketplaceController, List<Listing>>(
      MarketplaceController.new,
    );

class MarketplaceController extends AsyncNotifier<List<Listing>> {
  MarketplaceRepository get _repo => ref.read(marketplaceRepositoryProvider);

  @override
  Future<List<Listing>> build() async {
    return _safeFetch();
  }

  Future<List<Listing>> _safeFetch() async {
    try {
      final listings = await _repo.fetchListings();
      ref.read(marketplaceFeedMetaProvider).lastLoadedAt = DateTime.now();
      return listings;
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> load() async {
    state = const AsyncLoading();

    try {
      final data = await _repo.fetchListings();
      ref.read(marketplaceFeedMetaProvider).lastLoadedAt = DateTime.now();
      state = AsyncValue.data(data);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> createListing(Map<String, dynamic> payload) async {
    await _repo.createListing(payload);
    ref.invalidateSelf();
  }

  Future<void> updateListing(String id, Map<String, dynamic> payload) async {
    await _repo.updateListing(id, payload);

    ref.invalidateSelf();
    ref.invalidate(listingDetailsProvider(id));
  }

  Future<void> archiveListing(String id) async {
    await _repo.archiveListing(id);

    ref.invalidateSelf();
    ref.invalidate(listingDetailsProvider(id));
  }

  /// Permanently remove a listing from Marketplace while retaining history.
  Future<void> deleteListing(String id) async {
    await _repo.deleteListing(id);

    ref.invalidateSelf();
    ref.invalidate(listingDetailsProvider(id));
    ref.invalidate(sellerListingsProvider);
  }

  Future<void> publishListing(String id) async {
    await _repo.publishListing(id);

    ref.invalidateSelf();
    ref.invalidate(listingDetailsProvider(id));
  }

  /// Publish a listing from managed stock via the
  /// `marketplace.publish_listing_from_stock` RPC.
  ///
  /// Only the selected stock id, price, title, description and images are
  /// collected client-side; entity/variant/unit/location/quantity are
  /// resolved server-side under RLS. On success the marketplace cache is
  /// invalidated so the new listing appears immediately.
  Future<Listing> publishFromStock({
    required String stockId,
    required double pricePerUnit,
    String? title,
    String? description,
    List<String> images = const [],
  }) async {
    final listing = await _repo.publishListingFromStock(
      stockId: stockId,
      pricePerUnit: pricePerUnit,
      title: title,
      description: description,
      images: images,
    );

    // Refresh marketplace providers/cache so the freshly published listing
    // appears immediately in Marketplace.
    ref.invalidateSelf();
    ref.invalidate(eligibleStockProvider);

    return listing;
  }

  /// Publish a listing from managed stock, then attach the selected photos
  /// through the hardened media flow.
  ///
  /// The listing is published with an empty `images` array and every photo is
  /// uploaded against the returned listing id. Partial upload failures are
  /// reported — successful photos are preserved and marketplace/media state is
  /// refreshed from the backend.
  Future<ListingPublicationReport> publishListingWithImages({
    required String stockId,
    required double pricePerUnit,
    String? title,
    String? description,
    List<SelectedListingImage> images = const [],
  }) async {
    final report = await _repo.publishListingFromStockWithImages(
      stockId: stockId,
      pricePerUnit: pricePerUnit,
      title: title,
      description: description,
      images: images,
    );

    ref.invalidateSelf();
    ref.invalidate(eligibleStockProvider);
    if (report.listing.id.isNotEmpty) {
      ref.invalidate(listingDetailsProvider(report.listing.id));
      ref.invalidate(listingImageUrlsProvider(report.listing.id));
    }

    return report;
  }

  /// Publish a STANDALONE listing (no managed-stock reference).
  ///
  /// The listing is created as a draft via the direct `marketplace.listings`
  /// insert (authorized server-side by can_sell membership), photos are
  /// uploaded through the hardened media flow, and the listing is then
  /// activated via `marketplace.set_listing_status`.
  ///
  /// `stock_id` is intentionally null — no fabricated stock id is sent.
  /// `quantity_offered` (positive) and `unit_id` are required for standalone
  /// listings per the backend contract. `sellerEntityId` must be supplied by
  /// the entry point: the selected farm's owning entity for farm listings, or
  /// the active entity for generic Marketplace listings.
  Future<Listing> publishStandaloneListing({
    required String title,
    required double pricePerUnit,
    required String variantId,
    required String unitId,
    required double quantityOffered,
    required String locationId,
    required String sellerEntityId,
    String? description,
    List<SelectedListingImage> images = const [],
  }) async {
    final entityId = sellerEntityId.trim();
    if (entityId.isEmpty) {
      throw Exception('A selling entity is required before listing.');
    }

    // STEP 1 — Create the standalone draft (stock_id null).
    final listing = await _repo.createListing({
      'title': title,
      'description': description,
      'price_per_unit': pricePerUnit,
      'currency': 'KES',
      'variant_id': variantId,
      'unit_id': unitId,
      'quantity_offered': quantityOffered,
      'location_id': locationId,
      'entity_id': entityId,
      'stock_id': null,
    });

    var listingId = listing.id;
    if (listingId.isEmpty) {
      throw Exception('Listing was created but its id could not be read.');
    }

    // STEP 2 — Upload selected photos against the created listing id.
    for (final image in images) {
      try {
        await _repo.uploadListingImage(
          bytes: image.bytes,
          fileName: image.fileName,
          listingId: listingId,
        );
      } catch (_) {
        // Photo uploads are best-effort; the listing itself is already valid.
      }
    }

    // STEP 3 — Activate the standalone listing (set_listing_status permits
    // standalone activation; stock-backed listings retain stock validation).
    final activated = await _repo.setListingStatus(
      listingId: listingId,
      status: ListingStatus.active,
    );

    ref.invalidateSelf();
    ref.invalidate(listingDetailsProvider(listingId));
    if (activated.entityId.isNotEmpty) {
      _invalidateSellerListings(activated.entityId);
    }
    return activated;
  }

  Future<void> updateInventory({
    required String listingId,
    double? availableQuantity,
    double? reservedQuantity,
  }) async {
    await _repo.updateInventory(
      listingId: listingId,
      availableQuantity: availableQuantity,
      reservedQuantity: reservedQuantity,
    );

    ref.invalidateSelf();
    ref.invalidate(listingDetailsProvider(listingId));
  }

  /// Create or reuse the contact-unlock Finance obligation and payment attempt.
  ///
  /// The backend validates listing eligibility, buyer authorization, pricing,
  /// and idempotency. No client-side amount or entity is sent.
  Future<ContactUnlockPayment> requestContactUnlockPayment({
    required String listingId,
    required String phone,
    required String idempotencyKey,
  }) async {
    final payment = await _repo.requestContactUnlockPayment(
      listingId: listingId,
      phone: phone,
      idempotencyKey: idempotencyKey,
    );
    ref.invalidate(contactUnlockStatusProvider(listingId));
    return payment;
  }

  /// Read the active buyer's contact-unlock/payment status.
  Future<ContactUnlockStatus?> fetchContactUnlockStatus(String listingId) {
    return _repo.fetchContactUnlockStatus(listingId);
  }

  Future<SellerContact> fetchSellerContactForUnlock(String listingId) {
    return _repo.fetchSellerContactForUnlock(listingId);
  }

  /// Update ONLY the editable listing metadata via the canonical
  /// `marketplace.update_listing` RPC.
  ///
  /// [changes] must already be non-empty; the repository refuses to mutate
  /// when nothing changed, so no RPC is ever attempted for a no-op edit.
  /// On success the narrowest affected state is refreshed: the listing feed,
  /// this listing's details and the seller's listing list.
  Future<Listing> updateListingDetails({
    required String listingId,
    required ListingEditChanges changes,
  }) async {
    final updated = await _repo.updateListingDetails(
      listingId: listingId,
      changes: changes,
    );

    ref.invalidateSelf();
    ref.invalidate(listingDetailsProvider(listingId));
    _invalidateSellerListings(updated.entityId);
    return updated;
  }

  /// Activate or deactivate a listing via the canonical
  /// `marketplace.set_listing_status` RPC (active | inactive only).
  ///
  /// Activation stock validation stays backend-authoritative.
  Future<Listing> setListingStatus({
    required String listingId,
    required ListingStatus status,
  }) async {
    final updated = await _repo.setListingStatus(
      listingId: listingId,
      status: status,
    );

    ref.invalidateSelf();
    ref.invalidate(listingDetailsProvider(listingId));
    _invalidateSellerListings(updated.entityId);
    return updated;
  }

  void _invalidateSellerListings(String entityId) {
    if (entityId.isNotEmpty) {
      ref.invalidate(sellerListingsProvider(entityId));
    }
  }

  /// Upload a prepared (WebP, ≤ 2 MB) photo for an existing listing via the
  /// hardened `upload_media` flow.
  ///
  /// The backend attaches the photo to the listing; the client never writes
  /// `listing.images`. On success the listing photo providers are refreshed.
  Future<void> uploadListingPhoto({
    required String listingId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    await _repo.uploadListingImage(
      bytes: bytes,
      fileName: fileName,
      listingId: listingId,
    );

    ref.invalidate(listingImageUrlsProvider(listingId));
    ref.invalidate(listingMediaFilesProvider(listingId));
  }

  /// Delete a listing photo by `media.files.id` via `delete_media`.
  Future<void> deleteListingPhoto({
    required String listingId,
    required String fileId,
  }) async {
    await _repo.deleteListingImage(fileId);

    ref.invalidate(listingImageUrlsProvider(listingId));
    ref.invalidate(listingMediaFilesProvider(listingId));
  }

  /// Commit a Listing Edit: metadata AND/OR staged image changes.
  ///
  /// Save is selective and never performs unnecessary RPCs:
  ///   - `update_listing` runs ONLY when [changes] is non-empty.
  ///   - staged additions are uploaded via `upload_media` ONLY when the
  ///     [images] draft has them.
  ///   - staged removals are deleted via `delete_media` ONLY when present.
  ///
  /// The media flow is authoritative for photos: the client never writes
  /// `marketplace.listings.images`. Partial image failures are reported in the
  /// returned [ListingEditSaveReport]; the caller must not pretend a partial
  /// save fully succeeded.
  ///
  /// Throws when the metadata update itself fails (nothing was uploaded for
  /// that save attempt). Image uploads/deletes that fail are reported, not
  /// thrown, so partially-applied changes can be surfaced and refreshed.
  Future<ListingEditSaveReport> saveListingEdit({
    required String listingId,
    required ListingEditChanges changes,
    ListingEditImagesState images = const ListingEditImagesState(),
  }) async {
    final metadataChanged = !changes.isEmpty;
    final imagesChanged = images.hasChanges;

    if (!metadataChanged && !imagesChanged) {
      throw ArgumentError('No editable fields or images changed.');
    }

    // STEP 1 — Metadata, only when changed. Throws so the caller can surface
    // the metadata failure without pretending the save succeeded.
    Listing? updated;
    if (metadataChanged) {
      updated = await _repo.updateListingDetails(
        listingId: listingId,
        changes: changes,
      );
    }

    // STEP 2 — Staged image changes, only when the draft has them. Failures
    // are collected per photo so successful uploads/deletes are preserved and
    // the partial result is reported truthfully.
    //
    // Removals are applied BEFORE additions so a replacement photo never makes
    // the backend transiently exceed the 3-photo ceiling during the swap.
    final failures = <String>[];
    var removedCount = 0;
    var uploadedCount = 0;

    if (imagesChanged) {
      for (final fileId in images.removedIds) {
        try {
          await _repo.deleteListingImage(fileId);
          removedCount++;
        } catch (e) {
          failures.add(_describeImageChangeFailure(e));
        }
      }

      for (final image in images.addedImages) {
        try {
          await _repo.uploadListingImage(
            bytes: image.bytes,
            fileName: image.fileName,
            listingId: listingId,
          );
          uploadedCount++;
        } catch (e) {
          failures.add(_describeImageChangeFailure(e));
        }
      }
    }

    // STEP 3 — Refresh narrow state so the updated listing/media are visible.
    if (metadataChanged) {
      ref.invalidateSelf();
      ref.invalidate(listingDetailsProvider(listingId));
    }
    if (imagesChanged) {
      ref.invalidate(listingImageUrlsProvider(listingId));
      ref.invalidate(listingMediaFilesProvider(listingId));
      ref.invalidate(listingDetailsProvider(listingId));
      ref.invalidateSelf();
    }
    if (updated != null && updated.entityId.isNotEmpty) {
      _invalidateSellerListings(updated.entityId);
    }

    return ListingEditSaveReport(
      updatedListing: updated,
      uploadedCount: uploadedCount,
      removedCount: removedCount,
      imageFailures: failures,
    );
  }

  String _describeImageChangeFailure(Object error) {
    final text = '$error'.toLowerCase();
    if (text.contains('session has expired') ||
        text.contains('sign in') ||
        text.contains('authentication') ||
        text.contains('authorization')) {
      return 'Your session has expired. Please sign in again.';
    }
    if (text.contains('permission') ||
        text.contains('denied') ||
        text.contains('owner') ||
        text.contains('row-level')) {
      return "You don't have permission to change photos on this listing.";
    }
    if (text.contains('too large') ||
        text.contains('2 mb') ||
        text.contains('exceeds')) {
      return 'A photo was larger than the 2 MB limit.';
    }
    if (text.contains('socket') ||
        text.contains('connection') ||
        text.contains('network') ||
        text.contains('timeout') ||
        text.contains('failed to fetch')) {
      return "Couldn't reach the server. Check your connection and retry.";
    }
    final cleaned = text.startsWith('exception: ')
        ? text.substring('exception: '.length)
        : text;
    return cleaned.isEmpty ? 'Photo changes could not be applied.' : cleaned;
  }
}

/// ============================================================
/// DETAIL PROVIDERS
/// ============================================================
final listingDetailsProvider = FutureProvider.family<Listing?, String>((
  ref,
  id,
) async {
  final repo = ref.read(marketplaceRepositoryProvider);
  return repo.fetchListingById(id);
});

/// Order creation state for the buyer action on a listing.
sealed class BuyerOrderCreationState {
  const BuyerOrderCreationState();
}

class BuyerOrderIdle extends BuyerOrderCreationState {
  const BuyerOrderIdle();
}

class BuyerOrderLoading extends BuyerOrderCreationState {
  const BuyerOrderLoading();
}

class BuyerOrderSuccess extends BuyerOrderCreationState {
  final MarketplaceOrder order;
  const BuyerOrderSuccess(this.order);
}

class BuyerOrderFailure extends BuyerOrderCreationState {
  final String message;
  const BuyerOrderFailure(this.message);
}

/// Owns the loading -> success/failure lifecycle of a buyer order attempt.
class BuyerOrderController extends Notifier<BuyerOrderCreationState> {
  String? _retryKey;

  MarketplaceRepository get _repo => ref.read(marketplaceRepositoryProvider);

  @override
  BuyerOrderCreationState build() => const BuyerOrderIdle();

  Future<void> placeOrder({
    required String listingId,
    required double quantity,
  }) async {
    if (state is BuyerOrderLoading) return;

    final key = _retryKey ??= _newIdempotencyKey(listingId);
    state = const BuyerOrderLoading();

    try {
      final order = await _repo.createListingOrder(
        listingId: listingId,
        quantity: quantity,
        idempotencyKey: key,
      );
      _retryKey = null;
      state = BuyerOrderSuccess(order);
      ref.invalidate(buyerOrderDetailsProvider(order.id));
      ref.invalidate(buyerOrdersProvider);
      ref.invalidate(buyerOrderItemsProvider(order.id));
    } catch (error) {
      state = BuyerOrderFailure(_orderErrorMessage(error));
    }
  }

  void reset() {
    _retryKey = null;
    state = const BuyerOrderIdle();
  }

  String _newIdempotencyKey(String listingId) {
    final random = Random.secure();
    final token =
        '${random.nextInt(1 << 32).toRadixString(16)}'
        '${random.nextInt(1 << 32).toRadixString(16)}';
    return 'order:$listingId:$token';
  }

  String _orderErrorMessage(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('authentication required') ||
        text.contains('active buyer') ||
        text.contains('42501')) {
      return 'Sign in with an active buyer workspace to place this order.';
    }
    if (text.contains('own listing')) {
      return 'You cannot order your own listing.';
    }
    if (text.contains('listing not found or inactive') ||
        text.contains('listing stock is not active')) {
      return 'This listing is no longer available.';
    }
    if (text.contains('seller is inactive') ||
        text.contains('seller has no active verified business profile')) {
      return 'The seller is not currently accepting orders.';
    }
    if (text.contains('insufficient available stock')) {
      return 'There is not enough stock available for that quantity.';
    }
    if (text.contains('quantity must')) {
      return 'Enter a valid quantity greater than zero.';
    }
    if (text.contains('idempotency key reused')) {
      return 'This order attempt changed. Please try again.';
    }
    return 'The order could not be placed. Please try again.';
  }
}

final buyerOrderControllerProvider =
    NotifierProvider<BuyerOrderController, BuyerOrderCreationState>(
      BuyerOrderController.new,
    );

/// Basic buyer order status read path. The backend/RLS limits the row to the
/// authenticated buyer.
final buyerOrderDetailsProvider =
    FutureProvider.family<MarketplaceOrder?, String>((ref, orderId) async {
      final repo = ref.read(marketplaceRepositoryProvider);
      return repo.fetchBuyerOrder(orderId);
    });

/// Authenticated buyer order history. The backend/RLS scopes the rows.
final buyerOrdersProvider = FutureProvider<List<MarketplaceOrder>>((ref) async {
  final repo = ref.read(marketplaceRepositoryProvider);
  return repo.fetchBuyerOrders();
});

/// Item lines for one authenticated buyer order.
final buyerOrderItemsProvider =
    FutureProvider.family<List<BuyerOrderItem>, String>((ref, orderId) async {
      final repo = ref.read(marketplaceRepositoryProvider);
      return repo.fetchBuyerOrderItems(orderId);
    });

/// Current contact-unlock/payment state for the active buyer and listing.
final contactUnlockStatusProvider =
    FutureProvider.family<ContactUnlockStatus?, String>((ref, listingId) async {
      final repo = ref.read(marketplaceRepositoryProvider);
      return repo.fetchContactUnlockStatus(listingId);
    });

/// Seller contact details, gated by the backend's completed/unexpired unlock
/// check. Do not watch this provider unless the unlock status is confirmed.
final sellerContactForUnlockProvider =
    FutureProvider.family<SellerContact, String>((ref, listingId) async {
      final repo = ref.read(marketplaceRepositoryProvider);
      return repo.fetchSellerContactForUnlock(listingId);
    });

final sellerListingsProvider = FutureProvider.family<List<Listing>, String>((
  ref,
  sellerId,
) async {
  final repo = ref.read(marketplaceRepositoryProvider);
  return repo.fetchListings(sellerId: sellerId);
});

final sellerStatsProvider = FutureProvider.family<Map<String, dynamic>, String>(
  (ref, sellerId) async {
    final repo = ref.read(marketplaceRepositoryProvider);
    return repo.getSellerStats(sellerId);
  },
);

/// ============================================================
/// MANAGED-STOCK PROVIDERS (PHASE 1)
/// ============================================================

/// Eligible managed stock owned by the authenticated user.
///
/// Reads `commerce.stock_registry` (RLS-scoped, available quantity > 0).
/// Powers the Marketplace → Add Listing stock-selection screen.
final eligibleStockProvider = FutureProvider<List<StockItem>>((ref) async {
  // Scope to the ACTIVE entity context so a workspace switch cannot leak
  // another entity's stock (e.g. Farmer stock in the Trader workspace).
  final entityId = ref.watch(contextProvider.select((c) => c.entityId));
  final repo = ref.read(marketplaceRepositoryProvider);
  return repo.fetchEligibleStock(entityId: entityId);
});

/// Read-only details for a single managed stock record.
///
/// Used by the publish form to display product/variant, available
/// quantity, unit and location without letting the client edit them.
final stockItemDetailsProvider = FutureProvider.family<StockItem?, String>((
  ref,
  stockId,
) async {
  final repo = ref.read(marketplaceRepositoryProvider);
  return repo.fetchStockById(stockId);
});

/// ============================================================
/// LISTING IMAGE URLS (SIGNED, TEMPORARY)
/// ============================================================

/// Resolves a listing's media to temporary signed image URLs via
/// `media_get_by_context`.
///
/// Listing.images holds `media.files` IDs — never URLs. This provider is the
/// presentation/runtime representation of those references. Signed URLs expire
/// and must never be persisted; invalidate the provider to refresh them.
/// Public product specifications for a listing's canonical variant/item.
///
/// Read-only and best-effort; an empty list means the listing has no
/// structured attributes. The free-text description remains the source of
/// truth when no structured data exists.
final listingSpecificationsProvider =
    FutureProvider.family<List<ListingSpecification>, String>((
      ref,
      variantId,
    ) async {
      final repo = ref.read(marketplaceRepositoryProvider);
      return repo.fetchListingSpecifications(variantId);
    });

final listingImageUrlsProvider = FutureProvider.family<List<String>, String>((
  ref,
  listingId,
) async {
  final markSignedUrlsFetched = registerSignedUrlRefresh(ref);
  final repo = ref.read(marketplaceRepositoryProvider);
  final urls = await repo.fetchListingImageUrls(listingId);
  markSignedUrlsFetched();
  return urls;
});

/// Resolves a listing's photos (file id + temporary signed URL) via
/// `media_get_by_context`.
///
/// The file ids power per-photo deletion through `delete_media`; the signed
/// URLs are display-only and expire. Used by the listing image editor.
final listingMediaFilesProvider =
    FutureProvider.family<List<ListingImageFile>, String>((
      ref,
      listingId,
    ) async {
      final markSignedUrlsFetched = registerSignedUrlRefresh(ref);
      final repo = ref.read(marketplaceRepositoryProvider);
      final files = await repo.fetchListingImageFiles(listingId);
      if (files.isNotEmpty) markSignedUrlsFetched();
      return files;
    });

/// ============================================================
/// LOCATION SEARCH (STANDALONE LISTING PICKER)
/// ============================================================

/// Searches canonical `core.locations` by name for the seller-side location
/// picker fallback (used only when the active context has no location).
///
/// Read-only: never creates a location and never invents an id.
final locationSearchProvider =
    FutureProvider.family<List<({String id, String name})>, String>((
      ref,
      query,
    ) async {
      final repo = ref.read(marketplaceRepositoryProvider);
      return repo.searchLocations(query);
    });
