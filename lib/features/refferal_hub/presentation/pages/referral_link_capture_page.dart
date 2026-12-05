import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:famhub_app/features/refferal_hub/infrastructure/services/referral_link_service.dart';

/// Landing route for a validated `/r/CODE` deep link.
///
/// Link capture also happens in [ReferralLinkService] during app startup, so
/// this page is primarily a visible confirmation and fallback route for an
/// already-authenticated session.
class ReferralLinkCapturePage extends StatefulWidget {
  final String code;

  const ReferralLinkCapturePage({super.key, required this.code});

  @override
  State<ReferralLinkCapturePage> createState() =>
      _ReferralLinkCapturePageState();
}

class _ReferralLinkCapturePageState extends State<ReferralLinkCapturePage> {
  String? _code;

  @override
  void initState() {
    super.initState();
    _code = ReferralLinkService.normalizeCode(widget.code);
    unawaited(() async {
      await ReferralLinkService.instance.captureCode(widget.code);
      await ReferralLinkService.instance.ensureSignupSession();
    }());
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    final theme = Theme.of(context);
    final link = code == null
        ? null
        : ReferralLinkService.buildReferralUrl(code);

    return Scaffold(
      appBar: AppBar(title: const Text('Referral invitation')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.card_giftcard_outlined,
                      size: 48,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      code == null
                          ? 'This referral link is not valid.'
                          : 'Referral invitation captured',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      code == null
                          ? 'Ask the sender for a fresh Vunio referral link.'
                          : 'Create a new Vunio account to use this invitation.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (code != null && link != null) ...[
                      const SizedBox(height: 20),
                      Text(
                        code,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        link,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: link));
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Referral link copied.'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy),
                          label: const Text('Copy referral link'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
