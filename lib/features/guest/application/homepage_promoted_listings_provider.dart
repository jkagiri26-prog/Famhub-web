import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/features/marketplace/application/providers/marketplace_provider.dart';
import 'package:famhub_app/features/marketplace/domain/entities/listing.dart';
import 'package:famhub_app/features/marketplace/domain/enums/listing_status.dart';

/// Supplies the homepage with a compact, category-diverse preview of active
/// promoted marketplace listings. The homepage heading remains Marketplace.
final homepagePromotedListingsProvider = FutureProvider<List<Listing>>((ref) async {
  final repository = ref.read(marketplaceRepositoryProvider);
  final eligible = (await repository.fetchListings())
      .where(
        (listing) =>
            listing.status == ListingStatus.active && listing.isPromoted,
      )
      .toList();

  // Shuffle on each provider load so the same sellers/categories do not
  // always occupy the first positions.
  eligible.shuffle(Random());

  final selected = <Listing>[];
  final seenCategories = <String>{};

  for (final listing in eligible) {
    final category = (listing.commodityCategory ??
            listing.itemCategory ??
            listing.itemDomain ??
            listing.itemName ??
            listing.variantName ??
            listing.id)
        .trim()
        .toLowerCase();

    if (seenCategories.add(category)) {
      selected.add(listing);
      if (selected.length == 4) break;
    }
  }

  return selected;
});
