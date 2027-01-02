/// ============================================================
/// WORKSPACE CATALOG ITEM — Backend-driven workspace record
/// ============================================================
library;

/// A single active workspace record from `system.workspaces`.
class WorkspaceCatalogItem {
  final String id;
  final String name;
  /// Stable backend key; unlike the display name, this is suitable for routing.
  final String? workspaceKey;
  final String? description;
  final String? category;
  final String? iconKey;

  const WorkspaceCatalogItem({
    required this.id,
    required this.name,
    this.workspaceKey,
    this.description,
    this.category,
    this.iconKey,
  });

  factory WorkspaceCatalogItem.fromRow(Map<String, dynamic> row) {
    return WorkspaceCatalogItem(
      id: row['id']?.toString() ?? '',
      name: (row['name'] ??
              row['title'] ??
              row['display_name'] ??
              row['label'] ??
              'Workspace')
          .toString(),
      workspaceKey: (row['key'] ?? row['workspace_key'])?.toString(),
      description: (row['description'] ?? row['subtitle'] ?? row['summary'])
          ?.toString(),
      category: (row['category'] ??
              row['workspace_type'] ??
              row['type'])
          ?.toString(),
      iconKey: (row['icon'] ?? row['icon_key'] ?? row['icon_name'])
          ?.toString(),
    );
  }
}
