/// ============================================================
/// TRADER WORKSPACE GATE (FIRST-USE)
/// ============================================================
///
/// The Trader entry point preserves the authenticated context flow while
/// routing anonymous visitors to an isolated, read-only sample workspace.
/// Guests never wait for or query authenticated entity context.
/// ============================================================
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/core/context_engine/providers/context_provider.dart';
import 'package:famhub_app/core/session/session_provider.dart';
import 'package:famhub_app/shared/layouts/responsive_wrappers_widget.dart';
import 'package:famhub_app/shared/widgets/states/error_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/loading_state_widget.dart';

import 'business_hub_page.dart';
import 'create_business_page.dart';
import 'guest_trader_workspace.dart';

class TraderWorkspaceGate extends ConsumerWidget {
  const TraderWorkspaceGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Guest visitors use a self-contained sample workspace. This avoids
    // authenticated context selectors and all live Business Hub providers.
    if (!ref.watch(isAuthenticatedProvider)) {
      return const GuestTraderWorkspace();
    }

    final contextState = ref.watch(contextProvider);

    if (contextState.isLoading) {
      return const ResponsiveWrapper(
        child: LoadingStateWidget(message: 'Loading your business...'),
      );
    }

    final entityId = contextState.entityId;
    if (entityId == null || entityId.isEmpty) {
      if (contextState.isGuest) {
        return const GuestTraderWorkspace();
      }
      return ResponsiveWrapper(
        child: ErrorStateWidget(
          title: 'No active business entity',
          message:
              'We could not resolve an active business entity for '
              'your account. Please try again.',
          retryLabel: 'Retry',
          onRetry: () => ref.read(contextProvider.notifier).init(),
        ),
      );
    }

    final businessProfileId = contextState.businessProfileId;
    if (businessProfileId == null || businessProfileId.isEmpty) {
      return const CreateBusinessPage();
    }

    return const BusinessHubPage();
  }
}
