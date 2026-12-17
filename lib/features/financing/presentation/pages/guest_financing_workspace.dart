import 'package:flutter/material.dart';

import 'package:famhub_app/features/financing/presentation/widgets/financing_hub_widgets.dart';

/// Finance-hub-shaped guest preview using illustrative local content only.
class GuestFinancingWorkspace extends StatelessWidget {
  const GuestFinancingWorkspace({super.key});

  void _signIn(BuildContext context, String action) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.lock_outline),
        title: const Text('Sign in to continue'),
        content: Text(
          'You are viewing sample financing information. '
          'Sign in to $action and access your own account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Continue exploring'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        const FinancingHubHeader(
          title: 'Agri-Finance Hub',
          subtitle: 'Loans • Savings • Insurance • Input financing',
          description: 'Explore funding, savings and protection products '
              'from financial partners. This guest workspace uses sample '
              'categories and does not display live offers or approvals.',
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: .45),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(Icons.visibility_outlined,
                  size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Guest preview · Illustrative information only',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: () => _signIn(context, 'browse the published catalogue'),
                child: const Text('Sign in'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('Explore financing options',
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Browse the main product categories available in the hub.',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        _category(
          context,
          icon: Icons.account_balance_outlined,
          title: 'Loans',
          subtitle: 'Seasonal, working-capital and asset financing',
          examples: 'Crop production • Equipment • Business growth',
        ),
        const SizedBox(height: 10),
        _category(
          context,
          icon: Icons.savings_outlined,
          title: 'Savings',
          subtitle: 'Savings products and financial protection',
          examples: 'Regular savings • Goal-based savings',
        ),
        const SizedBox(height: 10),
        _category(
          context,
          icon: Icons.shield_outlined,
          title: 'Insurance',
          subtitle: 'Crop, livestock and farm risk protection',
          examples: 'Crop cover • Livestock cover',
        ),
        const SizedBox(height: 10),
        _category(
          context,
          icon: Icons.agriculture_outlined,
          title: 'Input financing',
          subtitle: 'Financing options for essential farm inputs',
          examples: 'Seed • Fertiliser • Crop protection',
        ),
        const SizedBox(height: 20),
        Text('How the hub works',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: const [
              ListTile(
                leading: Icon(Icons.verified_outlined),
                title: Text('Participating providers'),
                subtitle: Text('Provider verification and published offers are shown in the signed-in catalogue.'),
              ),
              Divider(height: 1),
              ListTile(
                leading: Icon(Icons.compare_arrows_outlined),
                title: Text('Compare options'),
                subtitle: Text('Review eligibility, terms and application requirements.'),
              ),
              Divider(height: 1),
              ListTile(
                leading: Icon(Icons.contact_support_outlined),
                title: Text('Make informed contact'),
                subtitle: Text('Review provider information before making contact.'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () => _signIn(context, 'open the verified provider catalogue'),
          icon: const Icon(Icons.storefront_outlined),
          label: const Text('Explore provider catalogue'),
        ),
        const SizedBox(height: 8),
        Text(
          'No provider is represented as verified here, and no live product terms, credit decision or approval is shown. All examples are illustrative.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _category(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String examples,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Icon(icon, color: theme.colorScheme.primary),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text('$subtitle\n$examples'),
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _signIn(context, 'view published $title products'),
      ),
    );
  }
}
