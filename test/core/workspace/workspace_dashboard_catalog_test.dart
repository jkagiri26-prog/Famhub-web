import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/core/workspace/application/workspace_dashboard_provider.dart';

void main() {
  group('WorkspaceDashboardCatalog operational mappings', () {
    test('Service Provider opens Extension Services', () {
      expect(
        WorkspaceDashboardCatalog.primaryModuleKeyFor('service_provider'),
        'extension_services',
      );
    });

    test('Knowledge Partner opens Knowledge Link', () {
      expect(
        WorkspaceDashboardCatalog.primaryModuleKeyFor('knowledge_partner'),
        'knowledge',
      );
    });

    test('workspace labels normalize before mapping', () {
      expect(
        WorkspaceDashboardCatalog.primaryModuleKeyFor(
          WorkspaceDashboardCatalog.normalizeType('Service Provider'),
        ),
        'extension_services',
      );
    });
  });
}
