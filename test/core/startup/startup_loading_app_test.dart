import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/core/startup/startup_loading_app.dart';

void main() {
  testWidgets('renders a lightweight startup shell without backend setup',
      (tester) async {
    await tester.pumpWidget(const StartupLoadingApp());

    expect(find.text('Vunio'), findsOneWidget);
    expect(find.text('Getting things ready…'), findsOneWidget);
    expect(
      find.text('This may take a moment on a slow connection.'),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
