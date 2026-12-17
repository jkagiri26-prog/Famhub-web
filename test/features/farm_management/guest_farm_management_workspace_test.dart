import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/features/farm_management/presentation/pages/guest_farm_management_workspace.dart';

void main() {
  testWidgets('guest preview exposes workspace tabs and sample data', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: GuestFarmManagementWorkspace()),
    ));

    expect(find.text('Farm Management'), findsOneWidget);
    expect(find.text('Guest preview · Sample data only'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('My Farms'), findsOneWidget);
    expect(find.text('Crops'), findsOneWidget);
    expect(find.text('Livestock'), findsOneWidget);
    expect(find.text('Activity Logs'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Kijani Demonstration Farm'), findsWidgets);
  });

  testWidgets('guest write action opens sign-in prompt', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: GuestFarmManagementWorkspace()),
    ));

    await tester.ensureVisible(find.text('Add farm activity'));
    await tester.tap(find.text('Add farm activity'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(find.textContaining('sample data'), findsOneWidget);
    expect(find.text('Continue exploring'), findsOneWidget);
  });
}
