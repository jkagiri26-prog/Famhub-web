import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:famhub_app/features/marketplace/application/providers/marketplace_provider.dart';
import 'package:famhub_app/features/marketplace/domain/entities/listing.dart';
import 'package:famhub_app/features/marketplace/presentation/widgets/listing_card_widget.dart';
import 'package:famhub_app/features/marketplace/presentation/widgets/promoted_listings_carousel.dart';

Listing _listing(String id) => Listing(
  id: id,
  title: 'Promoted listing $id',
  pricePerUnit: 125,
  images: const [],
  entityId: 'seller-$id',
  variantId: 'variant-$id',
  isPromoted: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

Future<void> _pumpCarousel(
  WidgetTester tester, {
  required double width,
  required List<Listing> listings,
  required List<String> imageLookups,
  bool compact = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        listingImageUrlsProvider.overrideWith((ref, listingId) async {
          imageLookups.add(listingId);
          return ['https://images.example/$listingId.webp'];
        }),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 900)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                height: 320,
                child: PromotedListingsCarousel(
                  listings: listings,
                  compact: compact,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets(
    'Marketplace starts on the first promoted card and loads images',
    (tester) async {
      final listings = List.generate(5, (index) => _listing('listing-$index'));
      final imageLookups = <String>[];

      await _pumpCarousel(
        tester,
        width: 390,
        listings: listings,
        imageLookups: imageLookups,
      );

      final pageView = tester.widget<PageView>(find.byType(PageView));
      final controller = pageView.controller!;
      expect(controller.viewportFraction, 154 / 390);
      expect(controller.initialPage % listings.length, 0);
      expect(imageLookups, contains('listing-0'));
      expect(imageLookups.length, greaterThan(1));
      expect(tester.getSize(find.byType(PageView)).height, 182 * 1.07);
      expect(tester.getSize(find.byType(ListingCardWidget).first).height, 182);
      expect(tester.getSize(find.byType(ListingCardWidget).first).width, 142);
    },
  );

  testWidgets('highlighted card scales up while side cards scale down', (
    tester,
  ) async {
    await _pumpCarousel(
      tester,
      width: 390,
      listings: List.generate(4, (index) => _listing('size-$index')),
      imageLookups: <String>[],
    );

    final scales = tester
        .widgetList<AnimatedScale>(
          find.descendant(
            of: find.byType(PageView),
            matching: find.byType(AnimatedScale),
          ),
        )
        .map((scale) => scale.scale)
        .toList();
    expect(scales, contains(1.07));
    expect(scales, contains(0.86));
  });

  testWidgets('Marketplace shows more cards across a desktop-width viewport', (
    tester,
  ) async {
    final imageLookups = <String>[];

    await _pumpCarousel(
      tester,
      width: 1200,
      listings: List.generate(8, (index) => _listing('desktop-$index')),
      imageLookups: imageLookups,
    );

    final pageView = tester.widget<PageView>(find.byType(PageView));
    final controller = pageView.controller!;
    expect(controller.viewportFraction, 188 / 1200);
    expect(
      tester.getSize(find.byType(PageView)).height,
      (176 / 1.35 + 74) * 1.07,
    );
  });

  testWidgets('compact homepage carousel keeps its existing page sizing', (
    tester,
  ) async {
    final listings = List.generate(3, (index) => _listing('home-$index'));

    await _pumpCarousel(
      tester,
      width: 390,
      listings: listings,
      imageLookups: <String>[],
      compact: true,
    );

    final pageView = tester.widget<PageView>(find.byType(PageView));
    final controller = pageView.controller!;
    expect(controller.viewportFraction, 0.30);
    expect(controller.initialPage, 10000);
    expect(tester.getSize(find.byType(PageView)).height, 168);
  });
}
