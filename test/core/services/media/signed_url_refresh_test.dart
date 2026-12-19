import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/core/services/media/signed_url_refresh.dart';

void main() {
  test('refreshes once at the configured safety margin', () async {
    var builds = 0;
    final provider = Provider<int>((ref) {
      final markFetched = registerSignedUrlRefresh(ref);
      markFetched();
      return ++builds;
    });
    final container = ProviderContainer(
      overrides: [
        signedUrlRefreshDelayProvider.overrideWith(
          (ref) => const Duration(milliseconds: 40),
        ),
      ],
    );
    addTearDown(container.dispose);

    final subscription = container.listen(provider, (_, _) {});
    expect(container.read(provider), 1);

    await Future<void>.delayed(const Duration(milliseconds: 15));
    expect(container.read(provider), 1);

    await Future<void>.delayed(const Duration(milliseconds: 45));
    expect(container.read(provider), 2);
    subscription.close();
  });

  test('cancels while unobserved and refreshes immediately on late resume',
      () async {
    var builds = 0;
    final provider = Provider<int>((ref) {
      final markFetched = registerSignedUrlRefresh(ref);
      markFetched();
      return ++builds;
    });
    final container = ProviderContainer(
      overrides: [
        signedUrlRefreshDelayProvider.overrideWith(
          (ref) => const Duration(milliseconds: 35),
        ),
      ],
    );
    addTearDown(container.dispose);

    final firstSubscription = container.listen(provider, (_, _) {});
    expect(container.read(provider), 1);
    firstSubscription.close();

    await Future<void>.delayed(const Duration(milliseconds: 45));
    expect(builds, 1);

    final resumedSubscription = container.listen(provider, (_, _) {});
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(container.read(provider), 2);
    resumedSubscription.close();
  });

  test('does not schedule a refresh when URL lookup fails', () async {
    var attempts = 0;
    final provider = FutureProvider<int>((ref) async {
      final markFetched = registerSignedUrlRefresh(ref);
      attempts++;
      if (attempts == 1) throw StateError('lookup failed');
      markFetched();
      return attempts;
    });
    final container = ProviderContainer(
      overrides: [
        signedUrlRefreshDelayProvider.overrideWith(
          (ref) => const Duration(milliseconds: 25),
        ),
      ],
    );
    addTearDown(container.dispose);

    final subscription = container.listen(provider, (_, _) {});
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(container.read(provider).hasError, isTrue);

    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(attempts, 1);
    subscription.close();
  });
}
