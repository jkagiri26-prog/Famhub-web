import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/core/policies/bootstrap/policy_bootstrap.dart';
import 'package:famhub_app/core/policies/domain/policy.dart';
import 'package:famhub_app/core/policies/registry/policy_rule_registry.dart';

void main() {
  setUp(PolicyRuleRegistry.clear);

  test('synchronous bootstrap registers all default policy declarations', () {
    bootstrapPoliciesSync();

    expect(PolicyRuleRegistry.registeredPolicyIds, hasLength(16));
    expect(
      PolicyRuleRegistry.hasPolicy(Policies.workflowExecution.id),
      isTrue,
    );
    expect(
      PolicyRuleRegistry.hasPolicy(Policies.regionRestriction.id),
      isTrue,
    );
    expect(
      PolicyRuleRegistry.defaultValueFor(Policies.maxImageUpload.id),
      6,
    );
  });
}
