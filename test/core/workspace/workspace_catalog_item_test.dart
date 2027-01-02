import 'package:flutter_test/flutter_test.dart';

import 'package:famhub_app/core/workspace/domain/workspace_catalog_item.dart';

void main() {
  group('WorkspaceCatalogItem.fromRow', () {
    test('parses stable key and display fields from system.workspaces', () {
      final item = WorkspaceCatalogItem.fromRow({
        'id': 'ws-1',
        'key': 'service_provider',
        'name': 'Service Provider',
        'description': 'Agricultural service providers',
        'category': 'Provider',
        'icon': 'support_agent',
      });

      expect(item.id, 'ws-1');
      expect(item.workspaceKey, 'service_provider');
      expect(item.name, 'Service Provider');
      expect(item.description, 'Agricultural service providers');
      expect(item.category, 'Provider');
      expect(item.iconKey, 'support_agent');
    });

    test('accepts alternate backend field names', () {
      final item = WorkspaceCatalogItem.fromRow({
        'id': 'ws-2',
        'workspace_key': 'future_partner',
        'title': 'Future Partner',
        'subtitle': 'A future workspace',
        'workspace_type': 'Partner',
        'icon_key': 'store',
      });

      expect(item.workspaceKey, 'future_partner');
      expect(item.name, 'Future Partner');
      expect(item.description, 'A future workspace');
      expect(item.category, 'Partner');
      expect(item.iconKey, 'store');
    });

    test('future workspace types require no frontend enum', () {
      final item = WorkspaceCatalogItem.fromRow({
        'id': 'ws-future',
        'key': 'labour_service',
        'name': 'Labour Service',
      });

      expect(item.workspaceKey, 'labour_service');
      expect(item.name, 'Labour Service');
      expect(item.category, isNull);
      expect(item.description, isNull);
      expect(item.iconKey, isNull);
    });
  });
}
