import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:famhub_app/features/refferal_hub/infrastructure/services/referral_link_service.dart';

class ReferralInviteLandingPage extends StatelessWidget {
  final PendingReferralAttribution pending;
  final VoidCallback onCreateAccount;
  final VoidCallback onSignIn;
  final VoidCallback onDismiss;

  const ReferralInviteLandingPage({
    super.key,
    required this.pending,
    required this.onCreateAccount,
    required this.onSignIn,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final link = ReferralLinkService.buildReferralUrl(pending.code);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.card_giftcard_outlined,
                        size: 52,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'You are invited to Vunio',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Create a new Vunio account to use this referral invitation.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 20),
                      Text(
                        pending.code,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        link,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: onCreateAccount,
                          child: const Text('Create account'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: onSignIn,
                          child: const Text('Sign in'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: link));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Invite copied. Install Vunio and open it to continue.',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.phone_android_outlined),
                        label: const Text('Copy invite for app install'),
                      ),
                      TextButton(
                        onPressed: onDismiss,
                        child: const Text('Not now'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
