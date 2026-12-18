import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/features/marketplace/application/providers/marketplace_provider.dart';
import 'package:famhub_app/features/marketplace/domain/entities/listing.dart';
import 'package:famhub_app/features/marketplace/domain/enums/listing_status.dart';

/// Supplies the homepage with a category-diverse preview of active promoted
/// marketplace listings. The homepage heading remains Marketplace.
final homepagePromotedListingsProvider = FutureProvider<List<Listing>>((ref) async {
  final repository = ref.read(marketplaceRepositoryProvider);
  // Fetch only a bounded set of active promoted listings for the homepage.
  // The Marketplace feed continues to use its existing full listing query.
  final eligible = await repository.fetchPromotedListingsPreview(limit: 32);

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
      if (selected.length == 8) break;
    }
  }

  return selected;
});
