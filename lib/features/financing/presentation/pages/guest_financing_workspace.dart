import 'package:flutter/material.dart';

import 'package:famhub_app/features/financing/presentation/widgets/financing_hub_widgets.dart';
import 'package:famhub_app/shared/widgets/headers/section_header_widget.dart';

/// Finance-hub-shaped guest preview using illustrative local content only.
class GuestFinancingWorkspace extends StatefulWidget {
  const GuestFinancingWorkspace({super.key});

  @override
  State<GuestFinancingWorkspace> createState() =>
      _GuestFinancingWorkspaceState();
}

class _GuestFinancingWorkspaceState extends State<GuestFinancingWorkspace> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  static const _categories = <(String, IconData, String)>[
    ('Loans', Icons.account_balance_wallet_outlined,
        'Seasonal, working-capital and asset financing'),
    ('Savings', Icons.savings_outlined,
        'Savings products and financial protection'),
    ('Insurance', Icons.health_and_safety_outlined,
        'Crop, livestock and farm risk protection'),
    ('Input financing', Icons.agriculture_outlined,
        'Financing options for essential farm inputs'),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _signIn(BuildContext context, String action) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.lock_outline),
        title: const Text('Sign in to continue'),
        content: Text(
          'You are viewing sample financing information. '
          'Sign in to $action and access the published catalogue.',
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

  bool _matches(String text) =>
      _query.isEmpty || text.toLowerCase().contains(_query.toLowerCase());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = _categories
        .where((item) => _matches('${item.$1} ${item.$3}'))
        .toList();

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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                  'Guest preview · Sample information only',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: () =>
                    _signIn(context, 'browse the provider catalogue'),
                child: const Text('Sign in'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          onChanged: (value) => setState(() => _query = value.trim()),
          onSubmitted: (_) =>
              _signIn(context, 'search published finance products'),
          decoration: InputDecoration(
            hintText: 'Search loans, savings, insurance...',
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    iconSize: 18,
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                  ),
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFF2E7D32),
                width: 1.4,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeaderWidget(title: 'Explore by category'),
        const SizedBox(height: 10),
        if (categories.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(child: Text('No sample categories match your search.')),
          )
        else
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.05,
            children: [
              for (final category in categories)
                _CategoryTile(
                  label: category.$1,
                  icon: category.$2,
                  onTap: () => _signIn(
                    context,
                    'view published ${category.$1.toLowerCase()} products',
                  ),
                ),
            ],
          ),
        const SizedBox(height: 20),
        const SectionHeaderWidget(title: 'Featured offers'),
        const SizedBox(height: 8),
        Text(
          'Examples of the kinds of products the hub is designed to list.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        _sampleOffer(
          context,
          title: 'Seasonal farm input financing',
          category: 'Input financing',
          description: 'Illustrative support for seed, fertiliser and crop care.',
          icon: Icons.agriculture_outlined,
        ),
        _sampleOffer(
          context,
          title: 'Farm equipment financing',
          category: 'Asset financing',
          description: 'An example of equipment and farm improvement funding.',
          icon: Icons.precision_manufacturing_outlined,
        ),
        _sampleOffer(
          context,
          title: 'Crop and livestock protection',
          category: 'Insurance',
          description: 'An example of risk-cover products for farm operations.',
          icon: Icons.shield_outlined,
        ),
        const SizedBox(height: 18),
        const SectionHeaderWidget(title: 'Participating providers'),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.account_balance_outlined,
                    color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Provider listings appear here when published and verified. '
                    'No real provider or offer is represented in this preview.',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeaderWidget(title: 'Go to'),
        const SizedBox(height: 8),
        _quickLink(
          context,
          icon: Icons.storefront_outlined,
          title: 'Provider catalogue',
          subtitle: 'Browse published products and providers',
        ),
        _quickLink(
          context,
          icon: Icons.description_outlined,
          title: 'My applications',
          subtitle: 'Review your finance applications',
        ),
        _quickLink(
          context,
          icon: Icons.support_agent_outlined,
          title: 'Finance support',
          subtitle: 'Get help with financing enquiries',
        ),
        const SizedBox(height: 8),
        Text(
          'All examples are illustrative. No live provider, financial terms, '
          'credit decision or approval is shown to guest visitors.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _sampleOffer(
    BuildContext context, {
    required String title,
    required String category,
    required String description,
    required IconData icon,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Icon(icon, color: theme.colorScheme.primary),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('$category · Sample\n$description'),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _signIn(context, 'view published product details'),
      ),
    );
  }

  Widget _quickLink(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: theme.colorScheme.primary),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _signIn(context, 'open $title'),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF2E7D32), Color(0xFF43A047)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}
