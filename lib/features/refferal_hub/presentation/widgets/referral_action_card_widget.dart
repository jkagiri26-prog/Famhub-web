import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ReferralActionCardWidget extends StatelessWidget {
  final String? referralCode;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;

  const ReferralActionCardWidget({
    super.key,
    this.referralCode,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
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
            _CodeContent(referralCode: referralCode!.trim()),
        ],
      ),
    );
  }
}

class _CodeContent extends StatelessWidget {
  final String referralCode;

  const _CodeContent({required this.referralCode});

  @override
  Widget build(BuildContext context) {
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
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.share),
                label: const Text('Share'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: referralCode));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Referral code copied.')),
                );
              },
              icon: const Icon(Icons.copy, color: Colors.white),
            ),
          ],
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
