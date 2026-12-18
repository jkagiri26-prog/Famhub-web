import 'dart:typed_data';

import '../entities/listing.dart';
import '../entities/stock_item.dart';
import '../enums/listing_status.dart';
import '../models/buyer_order_item.dart';
import '../models/contact_unlock_payment.dart';
import '../models/listing_edit_changes.dart';
import '../models/listing_image_file.dart';
import '../models/listing_publication.dart';
import '../models/listing_specification.dart';
import '../models/marketplace_order.dart';

/// Abstract repository contract for marketplace data operations.
///
/// Implementations handle the data source specifics.
abstract class MarketplaceRepository {
  Future<List<Listing>> fetchListings({
    String? category,
    String? searchQuery,
    String? sellerId,
    List<ListingStatus>? statusFilter,
  });

  /// Fetch a bounded set of active promoted listings for the homepage preview.
  ///
  /// The default preserves compatibility with demo and test repositories;
  /// production implementations should apply these filters on the server.
  Future<List<Listing>> fetchPromotedListingsPreview({int limit = 32}) async {
    final listings = await fetchListings(
      statusFilter: [ListingStatus.active],
    );
    return listings.where((listing) => listing.isPromoted).take(limit).toList();
  }

  Future<Listing?> fetchListingById(String id);

  /// Read public specifications attached to the listing's canonical product
  /// variant/item. Returns display-only name/value pairs; internal ids never
  /// leave the data layer.
  Future<List<ListingSpecification>> fetchListingSpecifications(
    String variantId,
  );

  Future<Listing> createListing(Map<String, dynamic> payload);

  Future<Listing> updateListing(String id, Map<String, dynamic> payload);

  Future<void> archiveListing(String id);

  /// Permanently remove a listing from Marketplace via the canonical delete RPC.
  /// Historical orders, unlocks, stock and reputation records are retained.
  Future<void> deleteListing(String id);

  Future<Listing> publishListing(String id);

  Future<void> updateInventory({
    required String listingId,
    double? availableQuantity,
    double? reservedQuantity,
  });

  Future<Map<String, dynamic>> getSellerStats(String sellerId);

  // ──────────────────────────────────────────────────────────
  // BUYER ORDERS
  // ──────────────────────────────────────────────────────────
  //
  // The server derives buyer/seller entities, price, currency, stock identity
  // and totals from the session and canonical listing. The client supplies
  // only the listing id, quantity and an idempotency key.

  /// Create an order from an active listing via
  /// `commerce.create_listing_order(uuid, numeric, text)`.
  Future<MarketplaceOrder> createListingOrder({
    required String listingId,
    required double quantity,
    required String idempotencyKey,
  });

  /// Read the authenticated buyer's order by id. RLS limits the result to
  /// orders owned by the current buyer profile.
  Future<MarketplaceOrder?> fetchBuyerOrder(String orderId);

  /// Read the authenticated buyer's order history. RLS limits rows to the
  /// current buyer profile.
  Future<List<MarketplaceOrder>> fetchBuyerOrders();

  /// Read the item lines for an authenticated buyer's order. RLS limits the
  /// parent order and its lines to the current buyer profile.
  Future<List<BuyerOrderItem>> fetchBuyerOrderItems(String orderId);

  /// Cancel a pending order as its authenticated buyer via
  /// `commerce.cancel_listing_order(uuid, text)`.
  Future<MarketplaceOrder> cancelListingOrder({
    required String orderId,
    String? reason,
  });

  /// Confirm delivery of a shipped order as its authenticated buyer via
  /// `commerce.confirm_listing_order_delivery(uuid, text)`.
  Future<MarketplaceOrder> confirmListingOrderDelivery({
    required String orderId,
    String? reason,
  });

  // ──────────────────────────────────────────────────────────
  // CONTACT UNLOCK PAYMENT LIFECYCLE
  // ──────────────────────────────────────────────────────────
  //
  // The backend owns listing eligibility, buyer authorization, Finance
  // obligation creation, payment-attempt creation, and idempotency. The
  // client only supplies the listing, phone number, and idempotency key.

  /// Create or reuse the contact-unlock Finance obligation and its M-Pesa
  /// payment attempt for the authenticated buyer.
  Future<ContactUnlockPayment> requestContactUnlockPayment({
    required String listingId,
    required String phone,
    required String idempotencyKey,
  });

  /// Read the authenticated buyer's current unlock and payment-attempt state.
  /// Returns null when no unlock has been started for this listing.
  Future<ContactUnlockStatus?> fetchContactUnlockStatus(String listingId);

  /// Reveal seller contact details only after the backend confirms a completed,
  /// unexpired contact unlock for the active buyer.
  Future<SellerContact> fetchSellerContactForUnlock(String listingId);

  // ──────────────────────────────────────────────────────────
  // MANAGED-STOCK PUBLISHING (PHASE 1)
  // ──────────────────────────────────────────────────────────
  //
  // Reads come from `commerce.stock_registry` (the existing inventory
  // system) scoped by RLS. Publishing is delegated entirely to the
  // `marketplace.publish_listing_from_stock` RPC — the client never
  // inserts into `marketplace.listings` and never submits entity_id,
  // variant_id, unit_id, location_id or listing quantity.

  /// Eligible managed stock owned by the authenticated user
  /// (available quantity > 0, scoped by RLS).
  ///
  /// [entityId] scopes the result to the ACTIVE entity context so a workspace
  /// switch does not leak another entity's stock (e.g. Farmer stock in the
  /// Trader workspace). Null keeps the previous RLS-only behaviour.
  Future<List<StockItem>> fetchEligibleStock({
    String? searchQuery,
    String? entityId,
  });

  /// Fetch a single managed stock record by id (scoped by RLS).
  Future<StockItem?> fetchStockById(String stockId);

  /// Publish a listing from an existing managed stock record via the
  /// `marketplace.publish_listing_from_stock` RPC.
  Future<Listing> publishListingFromStock({
    required String stockId,
    required double pricePerUnit,
    String? title,
    String? description,
    required List<String> images,
  });

  /// Publish a listing from managed stock and attach the selected photos.
  ///
  /// The listing is published with an empty `images` array; every photo is
  /// then uploaded through the hardened `upload_media` flow against the
  /// freshly-created listing id. Partial upload failures are reported in the
  /// returned report — the successful photos are never rolled back.
  Future<ListingPublicationReport> publishListingFromStockWithImages({
    required String stockId,
    required double pricePerUnit,
    String? title,
    String? description,
    List<SelectedListingImage> images = const [],
  });

  /// Upload a single prepared (WebP, ≤2 MB) image for an existing listing.
  Future<void> uploadListingImage({
    required Uint8List bytes,
    required String fileName,
    required String listingId,
  });

  /// Resolve temporary signed image URLs for a listing via
  /// `media_get_by_context`. Never persisted; display-only.
  Future<List<String>> fetchListingImageUrls(String listingId);

  /// Resolve a listing's photos (file id + temporary signed URL) via
  /// `media_get_by_context`.
  ///
  /// Unlike [fetchListingImageUrls], the file ids are preserved so the seller
  /// can delete individual photos through `delete_media`.
  Future<List<ListingImageFile>> fetchListingImageFiles(String listingId);

  /// Delete a listing image by `media.files.id` via `delete_media`.
  Future<void> deleteListingImage(String fileId);

  // ──────────────────────────────────────────────────────────
  // LISTING EDIT (PHASE — CANONICAL MUTATIONS)
  // ──────────────────────────────────────────────────────────
  //
  // Editing an existing listing goes exclusively through the two deployed
  // canonical RPCs. The client never writes `marketplace.listings` directly
  // and never submits entity/stock/variant/unit/location/images/status.
  //
  //   marketplace.update_listing(uuid, jsonb)   → metadata + standalone
  //                                                quantity/unit
  //   marketplace.set_listing_status(uuid, text) → active | inactive
  //
  // Authorization (auth.uid() + can_manage membership) is performed entirely
  // by the backend; no user id, entity id or ownership claim is sent here.

  /// Update ONLY the editable listing metadata (title, description,
  /// price_per_unit, currency — plus quantity_offered / unit_id for
  /// standalone listings) via `marketplace.update_listing`.
  ///
  /// [changes] carries only changed editable fields. When [changes.isEmpty]
  /// the caller must not invoke this method — no mutation is possible.
  Future<Listing> updateListingDetails({
    required String listingId,
    required ListingEditChanges changes,
  });

  /// Set a listing status to `active` or `inactive` via
  /// `marketplace.set_listing_status`.
  ///
  /// Only [ListingStatus.active] and [ListingStatus.inactive] are accepted;
  /// any other value is rejected before reaching the backend.
  /// Activation is stock-validated by the backend (quantity > 0).
  Future<Listing> setListingStatus({
    required String listingId,
    required ListingStatus status,
  });

  // ──────────────────────────────────────────────────────────
  // STANDALONE LISTING LOCATION PICKER
  // ──────────────────────────────────────────────────────────
  //
  // When the active entity context has no configured location, the seller
  // picks an existing canonical `core.locations` entry (read-only search).

  /// Search canonical `core.locations` entries by name.
  Future<List<({String id, String name})>> searchLocations(String query);

  /// Resolve display names for canonical `core.locations` ids (id → name).
  Future<Map<String, String>> fetchLocationNames(Set<String> locationIds);
}
