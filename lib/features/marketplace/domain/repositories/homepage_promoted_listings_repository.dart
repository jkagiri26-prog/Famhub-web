import '../entities/listing.dart';

/// Narrow read capability for the homepage Marketplace preview.
///
/// Kept separate from the full Marketplace repository contract so demo and
/// test repositories do not need to implement a homepage-only query.
abstract interface class HomepagePromotedListingsRepository {
  Future<List<Listing>> fetchHomepagePromotedListings({int limit = 32});
}
