import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Safety margin for the private media URLs, which currently expire after
/// 60 minutes. Refreshing at 55 minutes avoids knowingly serving expired URLs.
final signedUrlRefreshDelayProvider = Provider<Duration>(
  (ref) => const Duration(minutes: 55),
);

/// Registers an active-listener-only refresh lifecycle for a provider that
/// returns temporary signed media URLs.
///
/// Call the returned callback only after the URL lookup succeeds. The timer
/// is cancelled when the provider has no listeners or is disposed. If a
/// listener returns after the refresh deadline, the provider is invalidated
/// immediately instead of waiting for another full interval.
void Function() registerSignedUrlRefresh(Ref ref) {
  final refreshDelay = ref.watch(signedUrlRefreshDelayProvider);
  var hasListeners = true;
  DateTime? refreshAt;
  Timer? timer;

  void cancelTimer() {
    timer?.cancel();
    timer = null;
  }

  void scheduleRefresh() {
    cancelTimer();
    final deadline = refreshAt;
    if (!hasListeners || deadline == null) return;

    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      refreshAt = null;
      ref.invalidateSelf();
      return;
    }

    timer = Timer(remaining, () {
      timer = null;
      if (!hasListeners) return;
      refreshAt = null;
      ref.invalidateSelf();
    });
  }

  ref.onCancel(() {
    hasListeners = false;
    cancelTimer();
  });
  ref.onResume(() {
    hasListeners = true;
    scheduleRefresh();
  });
  ref.onDispose(() {
    hasListeners = false;
    refreshAt = null;
    cancelTimer();
  });

  return () {
    refreshAt = DateTime.now().add(refreshDelay);
    scheduleRefresh();
  };
}
