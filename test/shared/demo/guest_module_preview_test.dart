import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/shared/demo/guest_module_preview.dart';

void main() {
  testWidgets('shows a clearly labelled read-only guest preview',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GuestModulePreview(
            title: 'Logistics',
            subtitle: 'Shipments and tracking',
            icon: Icons.local_shipping_outlined,
            sections: [
              GuestPreviewSection(
                title: 'Shipment management',
                items: ['Organise deliveries'],
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Logistics'), findsOneWidget);
    expect(find.text('Guest preview · Sample information'), findsOneWidget);
    expect(find.text('Shipment management'), findsOneWidget);
    expect(find.text('Organise deliveries'), findsOneWidget);
    expect(find.textContaining('Preview information only'), findsOneWidget);
  });
}
