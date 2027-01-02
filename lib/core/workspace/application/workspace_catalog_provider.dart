/// ============================================================
/// WORKSPACE CATALOG PROVIDER — Backend-driven active workspace list
/// ============================================================
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/core/services/supabase_service.dart';
import 'package:famhub_app/core/workspace/domain/workspace_catalog_item.dart';

/// Loads active workspaces only. Membership and context eligibility are
/// deliberately resolved by their separate authenticated backend workflows.
final workspaceCatalogProvider =
    FutureProvider<List<WorkspaceCatalogItem>>((ref) async {
  final response = await SupabaseService.instance
      .from('workspaces', schema: 'system')
      .select()
      .eq('is_active', true);

  final rows = response as List;
  final items = rows
      .whereType<Map>()
      .map((r) => WorkspaceCatalogItem.fromRow(Map<String, dynamic>.from(r)))
      .where((item) => item.id.isNotEmpty)
      .toList();

  items.sort((a, b) {
    final keyCompare =
        (a.workspaceKey ?? '').compareTo(b.workspaceKey ?? '');
    return a.name.toLowerCase().compareTo(b.name.toLowerCase()) == 0
        ? keyCompare
        : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return items;
});
