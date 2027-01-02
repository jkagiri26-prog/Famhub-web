import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:famhub_app/core/workspace/application/workspace_dashboard_provider.dart';
import 'package:famhub_app/core/workspace/presentation/widgets/selected_workspace_only.dart';

void main() {
  Widget harness({
    required String? activeType,
    Widget? fallback,
  }) {
    return ProviderScope(
      overrides: [
        activeWorkspaceTypeProvider.overrideWithValue(activeType),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SelectedWorkspaceOnly(
            workspaceType: 'service_provider',
            fallback: fallback,
            child: const Text('provider operations'),
          ),
        ),
      ),
    );
  }

  testWidgets('shows operational UI only when its workspace is selected',
      (tester) async {
    await tester.pumpWidget(harness(activeType: 'service_provider'));

    expect(find.text('provider operations'), findsOneWidget);
  });

  testWidgets('hides operational UI and shows discovery fallback when another workspace is selected',
      (tester) async {
    await tester.pumpWidget(
      harness(
        activeType: 'farmer',
        fallback: const Text('Explore Services workspace'),
      ),
    );

    expect(find.text('provider operations'), findsNothing);
    expect(find.text('Explore Services workspace'), findsOneWidget);
  });

  testWidgets('fails closed while active workspace is unresolved',
      (tester) async {
    await tester.pumpWidget(harness(activeType: null));

    expect(find.text('provider operations'), findsNothing);
  });
}
