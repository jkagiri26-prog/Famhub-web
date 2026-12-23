import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:famhub_app/features/marketplace/presentation/widgets/listing_card_widget.dart';

Widget _wrap(Widget child, {double width = 320, double devicePixelRatio = 1}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(devicePixelRatio: devicePixelRatio),
      child: Scaffold(
        body: SizedBox(width: width, child: child),
      ),
    ),
  );
}

void main() {
  testWidgets('shows placeholder for a media id, never rendering the id', (
    tester,
  ) async {
    const mediaId = '9f1c2a5e-0000-4000-8000-000000000000';

    await tester.pumpWidget(
      _wrap(
        const ListingCardWidget(
          title: 'Fresh Tomatoes',
          subtitle: 'Test crop',
          price: 'KSh 150',
          location: 'Nairobi',
          imageUrl: mediaId,
        ),
      ),
    );

    expect(find.byIcon(Icons.agriculture_outlined), findsOneWidget);
    expect(find.textContaining(mediaId), findsNothing);
  });

  testWidgets('shows placeholder for a private storage path', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const ListingCardWidget(
          title: 'Fresh Tomatoes',
          subtitle: 'Test crop',
          price: 'KSh 150',
          location: 'Nairobi',
          imageUrl: 'listings/stock-1/private-image.webp',
        ),
      ),
    );

    expect(find.byIcon(Icons.agriculture_outlined), findsOneWidget);
    expect(find.textContaining('listings/stock-1'), findsNothing);
  });

  testWidgets('shows placeholder when no image is provided', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const ListingCardWidget(
          title: 'Fresh Tomatoes',
          subtitle: 'Test crop',
          price: 'KSh 150',
          location: 'Nairobi',
          imageUrl: null,
        ),
      ),
    );

    expect(find.byIcon(Icons.agriculture_outlined), findsOneWidget);
  });

  testWidgets('uses a smaller badge when requested for promoted cards', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const ListingCardWidget(
          title: 'Fresh Tomatoes',
          subtitle: 'Test crop',
          price: 'KSh 150',
          location: 'Nairobi',
          badge: 'PROMOTED',
          smallBadge: true,
        ),
      ),
    );

    final badge = tester.widget<Text>(find.text('PROMOTED'));
    expect(badge.style?.fontSize, 7);
  });

  testWidgets('keeps title, price and location visible', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const ListingCardWidget(
          title: 'Fresh Tomatoes',
          subtitle: 'Test crop',
          price: 'KSh 150/kg',
          location: 'Nairobi, Kenya',
          imageUrl: null,
        ),
      ),
    );

    expect(find.textContaining('Fresh Tomatoes'), findsOneWidget);
    expect(find.textContaining('Test crop'), findsOneWidget);
    expect(find.text('KSh 150/kg'), findsOneWidget);
    expect(find.text('Nairobi, Kenya'), findsOneWidget);
  });

  testWidgets('shows the shared seller identity on listing cards', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const ListingCardWidget(
          title: 'Fresh Tomatoes',
          subtitle: 'Test crop',
          price: 'KSh 150/kg',
          location: 'Nairobi, Kenya',
          sellerName: 'JK Agrovet · James',
          imageUrl: null,
        ),
      ),
    );

    expect(find.text('JK Agrovet · James'), findsOneWidget);
    expect(find.text('Nairobi, Kenya'), findsOneWidget);
  });

  testWidgets('sizes image decoding to card width and device pixel ratio', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const ListingCardWidget(
          title: 'Fresh Tomatoes',
          subtitle: 'Test crop',
          price: 'KSh 150',
          location: 'Nairobi',
          imageUrl: 'https://example.com/listing.webp',
        ),
        devicePixelRatio: 2,
      ),
    );

    final imageFinder = find.byType(Image);
    final image = tester.widget<Image>(imageFinder);
    final resizedImage = image.image as ResizeImage;
    final renderedImageWidth = tester.getSize(imageFinder).width;
    final expectedDecodeWidth = (renderedImageWidth * 2).round().clamp(
      160,
      1200,
    );

    expect(resizedImage.width, expectedDecodeWidth);
  });

  testWidgets('keeps image decode width within the safe minimum and maximum', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const ListingCardWidget(
          title: 'Fresh Tomatoes',
          subtitle: 'Test crop',
          price: 'KSh 150',
          location: 'Nairobi',
          imageUrl: 'https://example.com/listing.webp',
        ),
        devicePixelRatio: 0.25,
      ),
    );

    final minimumImage = tester.widget<Image>(find.byType(Image));
    expect((minimumImage.image as ResizeImage).width, 160);

    await tester.pumpWidget(
      _wrap(
        const ListingCardWidget(
          title: 'Fresh Tomatoes',
          subtitle: 'Test crop',
          price: 'KSh 150',
          location: 'Nairobi',
          imageUrl: 'https://example.com/listing.webp',
        ),
        devicePixelRatio: 5,
      ),
    );

    final maximumImage = tester.widget<Image>(find.byType(Image));
    expect((maximumImage.image as ResizeImage).width, 1200);
  });
}
