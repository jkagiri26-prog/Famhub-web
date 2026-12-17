import 'package:flutter/material.dart';

import 'package:famhub_app/shared/widgets/headers/module_header_widget.dart';

/// Isolated, read-only Trader workspace for anonymous visitors.
///
/// Uses illustrative local sample data only. It deliberately avoids the
/// authenticated entity/context selectors and live Business Hub providers.
class GuestTraderWorkspace extends StatelessWidget {
  const GuestTraderWorkspace({super.key});

  static const _tabs = <String>[
    'Overview',
    'Inventory',
    'Procurement',
    'Sales',
    'Listings',
    'Payments',
    'More',
  ];

  IconData _tabIcon(String tab) => switch (tab) {
        'Overview' => Icons.dashboard_outlined,
        'Inventory' => Icons.inventory_2_outlined,
        'Procurement' => Icons.shopping_cart_outlined,
        'Sales' => Icons.trending_up,
        'Listings' => Icons.storefront_outlined,
        'Payments' => Icons.payments_outlined,
        'More' => Icons.more_horiz,
        _ => Icons.circle_outlined,
      };

  void _promptSignIn(BuildContext context, String action) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.lock_outline),
        title: const Text('Sign in to continue'),
        content: Text(
          'You are exploring Trader with sample information. '
          'Sign in to $action for your own business.',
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
    return DefaultTabController(
        length: _tabs.length,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ModuleHeaderWidget(title: 'Trader'),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer
                          .withValues(alpha: .45),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.visibility_outlined,
                            size: 18, color: theme.colorScheme.primary),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Guest preview · Sample business data only',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              _promptSignIn(context, 'manage your business'),
                          child: const Text('Sign in'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.storefront_outlined, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Highland Fresh Traders · Nyeri County',
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('Sample'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Material(
              color: theme.scaffoldBackgroundColor,
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorColor: theme.colorScheme.primary,
                labelColor: theme.colorScheme.primary,
                unselectedLabelColor: Colors.grey.shade600,
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                tabs: [
                  for (final tab in _tabs)
                    Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_tabIcon(tab), size: 16),
                          const SizedBox(width: 4),
                          Text(tab),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(
                children: [
                  _overview(context),
                  _records(context, 'Inventory', Icons.inventory_2_outlined, const [
                    ('Tomatoes', '240 kg · Nairobi wholesale store', '40 kg reserved'),
                    ('White maize', '120 bags · Eldoret depot', 'Available for sale'),
                    ('Dairy meal', 'Out of stock · Main store', 'Restock required'),
                  ]),
                  _records(context, 'Procurement', Icons.shopping_cart_outlined, const [
                    ('Green Valley Farm Supplies', 'Weekly produce restock', 'KES 184,500 · Pending'),
                    ('Central Agro Ltd', 'Packaging materials', 'KES 96,000 · Received'),
                  ]),
                  _records(context, 'Sales orders', Icons.trending_up, const [
                    ('Savanna Hotel', '120 kg tomatoes', 'KES 78,000 · Confirmed'),
                    ('Naivas Fresh Desk', '60 bags white maize', 'KES 36,000 · Delivered'),
                    ('Kimathi Café', '10 crates produce', 'KES 12,500 · Cancelled'),
                  ]),
                  _records(context, 'Marketplace listings', Icons.storefront_outlined, const [
                    ('Fresh Tomatoes — Nairobi', 'KES 650 per kg', 'Active · 200 kg available'),
                    ('White Maize (Bags)', 'KES 4,800 per bag', 'Active · 120 bags available'),
                    ('Dairy Meal', 'KES 2,500 per bag', 'Paused · Out of stock'),
                  ]),
                  _records(context, 'Payments', Icons.payments_outlined, const [
                    ('Sales order payment', 'KES 36,000 · M-Pesa', 'Completed · Sample transaction'),
                    ('Hotel order payment', 'KES 78,000 · Bank', 'Pending · Sample transaction'),
                    ('Cancelled order refund', 'KES 12,500 · M-Pesa', 'Refunded · Sample transaction'),
                  ]),
                  _records(context, 'More', Icons.more_horiz, const [
                    ('Business profile', 'Business details and operating information', 'Sign in to manage your profile'),
                    ('Facilities and locations', 'Stores, branches and operating sites', 'Sample workspace information'),
                    ('Members and team', 'Business access and team responsibilities', 'Sign in to manage access'),
                  ]),
                ],
              ),
            ),
          ],
        ),
    );
  }

  Widget _overview(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 24),
      children: [
        Text('Business overview',
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Illustrative snapshot for the sample trading business.',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: const [
            _TraderMetric(label: 'Stock records', value: '3', icon: Icons.inventory_2_outlined),
            _TraderMetric(label: 'Open sales', value: '1', icon: Icons.shopping_bag_outlined),
            _TraderMetric(label: 'Active listings', value: '2', icon: Icons.storefront_outlined),
            _TraderMetric(label: 'Pending payments', value: '1', icon: Icons.payments_outlined),
          ],
        ),
        const SizedBox(height: 18),
        _section(context, 'Recent business activity', [
          ('Stock received', 'White maize · Eldoret depot · 16 Dec'),
          ('New sales order', 'Savanna Hotel · 120 kg tomatoes · 15 Dec'),
          ('Listing updated', 'Fresh Tomatoes — Nairobi · 14 Dec'),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _promptSignIn(context, 'record business activity'),
            icon: const Icon(Icons.add),
            label: const Text('Record business activity'),
          ),
        ),
      ],
    );
  }

  Widget _records(
    BuildContext context,
    String heading,
    IconData icon,
    List<(String, String, String)> records,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 24),
      children: [
        Text(heading,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Sample records only. No live business or payment data is shown.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < records.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  leading: CircleAvatar(child: Icon(icon, size: 20)),
                  title: Text(records[i].$1),
                  subtitle: Text('${records[i].$2}\n${records[i].$3}'),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _promptSignIn(context, 'open and manage $heading'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _promptSignIn(context, 'add or edit $heading'),
            icon: const Icon(Icons.add),
            label: Text('Add $heading record'),
          ),
        ),
      ],
    );
  }

  Widget _section(
    BuildContext context,
    String title,
    List<(String, String)> rows,
  ) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(rows[i].$1),
                subtitle: Text(rows[i].$2),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _promptSignIn(context, 'open this business record'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TraderMetric extends StatelessWidget {
  const _TraderMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 154,
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: theme.dividerColor),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(height: 8),
              Text(value,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              Text(label, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
