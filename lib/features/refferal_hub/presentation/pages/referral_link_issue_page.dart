import 'package:flutter/material.dart';

import 'package:famhub_app/features/refferal_hub/infrastructure/services/referral_link_service.dart';

class ReferralLinkIssuePage extends StatelessWidget {
  final ReferralLinkIssue issue;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  const ReferralLinkIssuePage({
    super.key,
    required this.issue,
    required this.onRetry,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTemporary = issue.type == ReferralLinkIssueType.temporary;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isTemporary
                            ? Icons.cloud_off_outlined
                            : Icons.link_off_outlined,
                        size: 52,
                        color: isTemporary
                            ? theme.colorScheme.primary
                            : theme.colorScheme.error,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        isTemporary
                            ? 'Could not verify this invitation'
                            : 'Referral link unavailable',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        issue.message,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 24),
                      if (issue.retryable)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: onRetry,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Try again'),
                          ),
                        ),
                      if (issue.retryable) const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: onDismiss,
                          child: const Text('Continue to Vunio'),
                        ),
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
