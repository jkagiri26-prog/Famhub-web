import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/core/subscription/domain/models/subscription_entitlements.dart';
import 'package:famhub_app/core/modules/domain/models/system_module.dart';
import 'package:famhub_app/core/context_engine/domain/models/entity_context.dart';
import 'package:famhub_app/core/capabilities/application/capability_engine.dart';
import 'package:famhub_app/core/runtime_decision/application/runtime_decision_engine.dart';
import 'package:famhub_app/core/runtime_decision/domain/runtime_request.dart';

void main() {
  final runtimeDecisionProviderSource = File(
    'lib/core/runtime_decision/application/runtime_decision_provider.dart',
  ).readAsStringSync();
  final featureAccess = File(
    'lib/core/feature_flags/application/providers/feature_access_provider.dart',
  ).readAsStringSync();
  final decisionEngine = File(
    'lib/core/access/access_decision_engine.dart',
  ).readAsStringSync();
  final resolverRepository = File(
    'lib/core/subscription/infrastructure/repositories/subscription_entitlements_repository.dart',
  ).readAsStringSync();
  final contextMigration = File(
    'supabase/migrations/20261209000001_auth_session_bound_entity_context.sql',
  ).readAsStringSync();
  final contextSync = File(
    'lib/core/context_engine/services/context_sync_service.dart',
  ).readAsStringSync();
  final centre = File(
    'lib/features/subscription_billing/presentation/pages/subscription_centre_page.dart',
  ).readAsStringSync();

  group('Shared entitlement integration', () {
    test('paid modules consume canonical capabilities', () {
      expect(featureAccess, contains('subscriptionEntitlementsProvider'));
      expect(featureAccess, contains('entitlements.allowsModuleForEntity(appContext.entityId, featureKey)'));
      expect(featureAccess, contains('requiresPaidEntitlement'));
      expect(featureAccess, contains('module.requiresSubscription'));
      expect(featureAccess, contains('module.premiumOnly'));
    });

    test('unverified capabilities fail closed for paid modules', () {
      expect(
        featureAccess,
        contains('entitlements == null ||'),
      );
      expect(featureAccess, contains('return false'));
    });

    test('roles and free access are not replaced by subscription checks', () {
      expect(decisionEngine, contains('bool checkTier = true'));
      expect(featureAccess, contains('role: appContext.role'));
      expect(featureAccess, contains('checkTier: !requiresPaidEntitlement'));
      expect(featureAccess, contains('else {'));
      expect(
        featureAccess,
        contains('subscriptionAccess.hasAccess(featureKey)'),
      );
    });

    test('workspace context never supplies a hardcoded subscription tier', () {
      expect(contextMigration, contains('core.current_auth_session_id()'));
      expect(contextMigration, isNot(contains("'tier', 'free'")));
      expect(contextSync, isNot(contains("context['tier']")));
    });

    test('paid capability must match the exact active Entity', () {
      const snapshot = SubscriptionEntitlements(
        verified: true,
        isActive: true,
        isFuture: false,
        isExpired: false,
        entityId: 'entity-a',
        billingOwnerType: 'entity',
        planName: 'test',
        billingCycle: 'monthly',
        startDate: null,
        endDate: null,
        capabilities: {'farm_management'},
      );
      expect(snapshot.allowsModuleForEntity('entity-a', 'farm_management'), isTrue);
      expect(snapshot.allowsModuleForEntity('entity-b', 'farm_management'), isFalse);
      expect(snapshot.allowsModuleForEntity(null, 'farm_management'), isFalse);
      expect(SubscriptionEntitlements.unverified.allowsModuleForEntity('entity-a', 'farm_management'), isFalse);
    });

    test('Flutter uses the backend resolver and no hardcoded plans', () {
      expect(
        resolverRepository,
        contains('resolve_my_subscription_entitlements'),
      );
      expect(resolverRepository, isNot(contains('annual')));
      expect(resolverRepository, isNot(contains('features_json')));
      expect(resolverRepository, isNot(contains('service_role')));
      expect(resolverRepository, isNot(contains('p_amount')));
    });

    test('confirmed activation refreshes shared entitlements', () {
      expect(centre, contains('subscriptionEntitlementsProvider'));
      expect(
        centre,
        contains('ref.invalidate(subscriptionEntitlementsProvider)'),
      );
      expect(centre, isNot(contains('confirm_annual_subscription')));
    });
  });
  group('Runtime decision Entity entitlement boundary', () {
    RuntimeDecisionEngine engine({
      required Map<String, SystemModule> modules,
      SubscriptionEntitlements? entitlements,
      String? entityId = 'entity-a',
    }) {
      return RuntimeDecisionEngine(
        capabilityEngine: CapabilityEngine.withDefaults(
          organizationId: 'entity-a',
          enableAll: true,
        ),
        policyEngine: null,
        accessEngine: null,
        context: EntityContext(
          entityId: entityId,
          role: 'farmer',
          isGuest: false,
          isLoading: false,
        ),
        runtimeFlags: const {},
        entitlements: entitlements,
        modules: modules,
      );
    }

    const paidModule = SystemModule(
      moduleKey: 'farm_management',
      displayName: 'Farm Management',
      isEnabled: true,
      premiumOnly: true,
    );
    const freeModule = SystemModule(
      moduleKey: 'marketplace',
      displayName: 'Marketplace',
      isEnabled: true,
    );
    const activeEntitlement = SubscriptionEntitlements(
      verified: true,
      isActive: true,
      isFuture: false,
      isExpired: false,
      entityId: 'entity-a',
      billingOwnerType: 'entity',
      planName: 'test',
      billingCycle: 'monthly',
      startDate: null,
      endDate: null,
      capabilities: {'farm_management'},
    );

    test('paid module requires an active entitlement for the exact Entity', () {
      const request = RuntimeRequest(
        action: 'open',
        module: 'farm_management',
      );
      expect(
        engine(modules: const {'farm_management': paidModule}).evaluate(request).allowed,
        isFalse,
      );
      expect(
        engine(
          modules: const {'farm_management': paidModule},
          entitlements: activeEntitlement,
        ).evaluate(request).allowed,
        isTrue,
      );
      expect(
        engine(
          modules: const {'farm_management': paidModule},
          entitlements: activeEntitlement,
          entityId: 'entity-b',
        ).evaluate(request).allowed,
        isFalse,
      );
    });

    test('free module remains available without a subscription', () {
      final decision = engine(
        modules: const {'marketplace': freeModule},
      ).evaluate(
        const RuntimeRequest(action: 'open', module: 'marketplace'),
      );
      expect(decision.allowed, isTrue);
    });

    test('missing module metadata fails closed', () {
      final decision = engine(
        modules: const {},
        entitlements: activeEntitlement,
      ).evaluate(
        const RuntimeRequest(action: 'open', module: 'farm_management'),
      );
      expect(decision.allowed, isFalse);
    });

    test('missing RBAC engine does not silently allow a permission request', () {
      final decision = engine(
        modules: const {'marketplace': freeModule},
      ).evaluate(
        const RuntimeRequest(
          action: 'open',
          module: 'marketplace',
          permission: 'marketplace.access',
        ),
      );
      expect(decision.allowed, isFalse);
    });

    test('runtime provider waits for module metadata and RBAC policy', () {
      expect(runtimeDecisionProviderSource, contains('ref.watch(moduleProvider)'));
      expect(runtimeDecisionProviderSource, contains('accessPolicyAsync.asData == null'));
      expect(runtimeDecisionProviderSource, contains('modules: modulesByKey'));
    });

    test('backend subscription metadata column names are parsed', () {
      final module = SystemModule.fromMap({
        'module_key': 'farm_management',
        'module_name': 'Farm Management',
        'is_enabled': true,
        'is_premium': true,
        'required_subscription': 'farm_management',
      });
      expect(module.premiumOnly, isTrue);
      expect(module.requiresSubscription, isTrue);
    });

    test('free-tier module metadata does not require a paid entitlement', () {
      final module = SystemModule.fromMap({
        'module_key': 'profile',
        'module_name': 'Profile',
        'is_enabled': true,
        'is_premium': false,
        'required_subscription': 'free',
      });
      expect(module.requiresSubscription, isFalse);
      expect(module.premiumOnly, isFalse);
    });

    test('free-tier label is case and whitespace insensitive', () {
      final module = SystemModule.fromMap({
        'module_key': 'profile',
        'module_name': 'Profile',
        'is_enabled': true,
        'required_subscription': ' FREE ',
      });
      expect(module.requiresSubscription, isFalse);
    });

    test('explicit paid requirement remains enforced', () {
      final module = SystemModule.fromMap({
        'module_key': 'farm_management',
        'module_name': 'Farm Management',
        'is_enabled': true,
        'requires_subscription': true,
        'required_subscription': 'free',
      });
      expect(module.requiresSubscription, isTrue);
    });
  });

}
