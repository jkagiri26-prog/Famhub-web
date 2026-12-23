import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'listing_card_widget.dart';
import 'listing_status_badge.dart';
import '../../domain/entities/listing.dart';
import '../../domain/enums/listing_status.dart';
import '../../application/providers/marketplace_provider.dart';
import '../pages/product_details_page.dart';

/// Reusable listing tile with navigation, status badge, and card display.
/// Used in marketplace_page, seller_profile_page, and anywhere listings render.
class ListingTile extends ConsumerWidget {
  final Listing listing;
  final bool compact;
  final bool showPromotedBadge;
  final bool loadImage;
  final bool smallPromotedBadge;

  const ListingTile({
    super.key,
    required this.listing,
    this.compact = false,
    this.showPromotedBadge = true,
    this.loadImage = true,
    this.smallPromotedBadge = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showBadge = listing.status != ListingStatus.active;

    final resolvedImages = loadImage
        ? ref.watch(listingImageUrlsProvider(listing.id)).value ?? const []
        : const <String>[];

    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ProductDetailsPage(listingId: listing.id),
          ),
        );
      },
      child: ListingCardWidget(
        title: listing.title,
        subtitle: listing.description ?? '',
        price: listing.displayPrice,
        location:
            listing.locationShortName ??
            listing.locationName ??
            'Location unavailable',
        sellerName: listing.sellerName,
        imageUrl: resolvedImages.isEmpty ? null : resolvedImages.first,
        badge: showPromotedBadge && listing.isPromoted ? 'PROMOTED' : null,
        compact: compact,
        smallBadge: smallPromotedBadge,
        trailing: showBadge ? ListingStatusBadge(status: listing.status) : null,
      ),
    );
  }
}
