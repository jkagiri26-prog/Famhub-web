import 'package:flutter_test/flutter_test.dart';

import 'package:famhub_app/core/composition/domain/models/runtime_module.dart';
import 'package:famhub_app/core/composition/router/dynamic_route_registrar.dart';
import 'package:famhub_app/core/router/route_names.dart';

void main() {
  setUp(() {
    ModulePageRegistry.clear();
    bootstrapModulePageBuilders();
  });

  group('canonical workspace route registration', () {
    test('farm route exists before runtime modules finish loading', () {
      final signature = DynamicRouteRegistrar.routeSignature(const []);

      expect(signature, contains((AppRoutes.farmName, AppRoutes.farm)));
    });

    test('farm route identity does not depend on runtime module availability',
        () {
      final beforeLoad = DynamicRouteRegistrar.routeSignature(const []);
      final moduleDisabled = DynamicRouteRegistrar.routeSignature([
        RuntimeModule(
          moduleId: 'farm_management',
          displayName: 'Farm Management',
          route: AppRoutes.farm,
          isEnabled: false,
        ),
      ]);
      final moduleEnabled = DynamicRouteRegistrar.routeSignature([
        RuntimeModule(
          moduleId: 'farm_management',
          displayName: 'Farm Management',
          route: AppRoutes.farm,
        ),
      ]);

      final expected = (AppRoutes.farmName, AppRoutes.farm);
      expect(beforeLoad, contains(expected));
      expect(moduleDisabled, contains(expected));
      expect(moduleEnabled, contains(expected));
    });
  });
}
