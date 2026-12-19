import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/core/services/media/signed_url_refresh.dart';

void main() {
  test('uses the 55-minute signed URL safety margin by default', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      container.read(signedUrlRefreshDelayProvider),
      const Duration(minutes: 55),
    );
  });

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
          (ref) => const Duration(milliseconds: 200),
        ),
      ],
    );
    addTearDown(container.dispose);

    final subscription = container.listen(provider, (_, _) {});
    expect(container.read(provider), 1);

    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(provider), 1);

    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(container.read(provider), 2);
    subscription.close();
  });

  test(
    'does not run a timer without a listener and refreshes on first listen',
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
            (ref) => const Duration(milliseconds: 60),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(provider), 1);

      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(builds, 1);

      final subscription = container.listen(provider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(container.read(provider), 2);
      subscription.close();
    },
  );

  test(
    'cancels its timer when the last listener disappears and refreshes on resume',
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
            (ref) => const Duration(milliseconds: 100),
          ),
        ],
      );
      addTearDown(container.dispose);

      final firstSubscription = container.listen(provider, (_, _) {});
      expect(container.read(provider), 1);
      firstSubscription.close();

      await Future<void>.delayed(const Duration(milliseconds: 130));
      expect(builds, 1);

      final resumedSubscription = container.listen(provider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(container.read(provider), 2);
      resumedSubscription.close();
    },
  );

  test('multiple listeners share one refresh timer', () async {
    var builds = 0;
    final provider = Provider<int>((ref) {
      final markFetched = registerSignedUrlRefresh(ref);
      markFetched();
      return ++builds;
    });
    final container = ProviderContainer(
      overrides: [
        signedUrlRefreshDelayProvider.overrideWith(
          (ref) => const Duration(milliseconds: 120),
        ),
      ],
    );
    addTearDown(container.dispose);

    final firstSubscription = container.listen(provider, (_, _) {});
    final secondSubscription = container.listen(provider, (_, _) {});
    expect(container.read(provider), 1);

    await Future<void>.delayed(const Duration(milliseconds: 170));
    expect(container.read(provider), 2);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(builds, 2);

    firstSubscription.close();
    secondSubscription.close();
  });

  test('cancels the timer when the provider is disposed', () async {
    var builds = 0;
    final provider = Provider<int>((ref) {
      final markFetched = registerSignedUrlRefresh(ref);
      markFetched();
      return ++builds;
    });
    final container = ProviderContainer(
      overrides: [
        signedUrlRefreshDelayProvider.overrideWith(
          (ref) => const Duration(milliseconds: 60),
        ),
      ],
    );

    container.listen(provider, (_, _) {});
    expect(container.read(provider), 1);
    container.dispose();

    await Future<void>.delayed(const Duration(milliseconds: 90));
    expect(builds, 1);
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
