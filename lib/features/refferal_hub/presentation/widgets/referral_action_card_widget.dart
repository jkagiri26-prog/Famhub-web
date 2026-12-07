import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'package:famhub_app/features/refferal_hub/infrastructure/services/referral_link_service.dart';

class ReferralActionCardWidget extends StatelessWidget {
  final String? referralCode;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final Future<ShareResult> Function(ShareParams params)? shareAction;

  const ReferralActionCardWidget({
    super.key,
    this.referralCode,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
    this.shareAction,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: primary,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Text(
            'Your Referral Code',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 8),
          if (isLoading)
            const _CodeLoading()
          else if (errorMessage != null)
            _CodeUnavailable(message: errorMessage!, onRetry: onRetry)
          else if (referralCode == null || referralCode!.trim().isEmpty)
            _CodeUnavailable(
              message: 'Referral code is unavailable.',
              onRetry: onRetry,
            )
          else
            _CodeContent(
              referralCode: referralCode!.trim(),
              shareAction: shareAction,
            ),
        ],
      ),
    );
  }
}

class _CodeContent extends StatelessWidget {
  final String referralCode;
  final Future<ShareResult> Function(ShareParams params)? shareAction;

  const _CodeContent({required this.referralCode, this.shareAction});

  @override
  Widget build(BuildContext context) {
    final referralLink = ReferralLinkService.buildReferralUrl(referralCode);
    final shareMessage =
        'Join me on Vunio and grow your agribusiness: $referralLink';

    return Column(
      children: [
        Text(
          referralCode,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            referralLink,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: referralLink));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Referral link copied.')),
                  );
                },
                icon: const Icon(Icons.link),
                label: const Text('Copy link'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Builder(
                builder: (shareContext) => OutlinedButton.icon(
                  onPressed: () async {
                    final box = shareContext.findRenderObject() as RenderBox?;
                    final params = ShareParams(
                      text: shareMessage,
                      subject: 'Join Vunio',
                      sharePositionOrigin: box == null
                          ? null
                          : box.localToGlobal(Offset.zero) & box.size,
                    );
                    try {
                      final result =
                          await (shareAction ?? SharePlus.instance.share)(
                            params,
                          );
                      if (!context.mounted) return;
                      final message = switch (result.status) {
                        ShareResultStatus.success => 'Referral link shared.',
                        ShareResultStatus.dismissed => 'Sharing cancelled.',
                        ShareResultStatus.unavailable =>
                          'Sharing is unavailable on this device.',
                      };
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(message)));
                    } on PlatformException {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not share the referral link.'),
                        ),
                      );
                    } catch (_) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not share the referral link.'),
                        ),
                      );
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70),
                  ),
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Share link'),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: referralCode));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Referral code copied.')),
            );
          },
          style: TextButton.styleFrom(foregroundColor: Colors.white70),
          icon: const Icon(Icons.copy_all_outlined, size: 16),
          label: const Text('Copy referral code'),
        ),
      ],
    );
  }
}

class _CodeLoading extends StatelessWidget {
  const _CodeLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              color: Colors.white,
              strokeWidth: 2,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Loading your referral code…',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _CodeUnavailable extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const _CodeUnavailable({required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: Colors.white70),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Retry'),
            ),
          ],
        ],
      ),
    );
  }
}
