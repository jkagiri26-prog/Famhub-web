import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/core/workspace/application/workspace_dashboard_provider.dart';

/// Renders operational workspace UI only while that workspace is selected.
///
/// This is a presentation boundary, not an authorization check. Backend
/// membership, Entity permissions and feature entitlements remain mandatory.
/// Consumer-facing services should not be wrapped in this widget merely
/// because their provider operates a corresponding workspace.
class SelectedWorkspaceOnly extends ConsumerWidget {
  const SelectedWorkspaceOnly({
    required this.workspaceType,
    required this.child,
    this.fallback,
    super.key,
  });

  /// Canonical workspace type/key (for example: farmer, service_provider).
  final String workspaceType;
  final Widget child;

  /// Optional discovery/activation entry point shown while unselected.
  /// When omitted, the operational interface is hidden completely.
  final Widget? fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeType = ref.watch(activeWorkspaceTypeProvider);
    final requiredType =
        WorkspaceDashboardCatalog.normalizeType(workspaceType);
    if (requiredType == null || activeType != requiredType) {
      return fallback ?? const SizedBox.shrink();
    }
    return child;
  }
}
