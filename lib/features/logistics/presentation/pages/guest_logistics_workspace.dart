import 'package:flutter/material.dart';

import 'package:famhub_app/shared/layouts/adaptive_content_grid.dart';
import 'package:famhub_app/shared/widgets/cards/kpi_card.dart';
import 'package:famhub_app/shared/widgets/headers/module_header_widget.dart';

/// Logistics dashboard-shaped guest preview backed only by local sample data.
class GuestLogisticsWorkspace extends StatelessWidget {
  const GuestLogisticsWorkspace({super.key});

  void _signIn(BuildContext context, String action) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.lock_outline),
        title: const Text('Sign in to continue'),
        content: Text(
          'This Logistics workspace contains sample information only. '
          'Sign in to $action using your own records.',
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
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      children: [
        const ModuleHeaderWidget(
          title: 'Logistics',
          subtitle: 'Shipments • Transport • Tracking',
        ),
        const SizedBox(height: 12),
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
                  'Guest preview · Sample logistics data only',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: () => _signIn(context, 'manage shipments and transport'),
                child: const Text('Sign in'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdaptiveContentGrid(
          items: const [
            KPICard(
              label: 'Active shipments',
              value: '4',
              icon: Icons.local_shipping_outlined,
            ),
            KPICard(
              label: 'Assigned transport',
              value: '3',
              icon: Icons.person_pin_circle_outlined,
            ),
            KPICard(
              label: 'Pending assignments',
              value: '1',
              icon: Icons.schedule_outlined,
            ),
          ],
          mobileColumns: 1,
          tabletColumns: 3,
          desktopColumns: 3,
        ),
        const SizedBox(height: 20),
        _section(
          context,
          title: 'Shipment management',
          subtitle: 'Illustrative sample shipments',
          icon: Icons.inventory_2_outlined,
          rows: const [
            ('Coffee collection · Nyeri', '1,250 kg · Ready for collection', 'Scheduled'),
            ('Fresh produce · Karatina', '320 crates · In transit', 'In progress'),
            ('Maize delivery · Nanyuki', '80 bags · Awaiting dispatch', 'Pending'),
          ],
          onTap: () => _signIn(context, 'view and manage shipments'),
        ),
        const SizedBox(height: 18),
        _section(
          context,
          title: 'Transport coordination',
          subtitle: 'Sample transport assignments',
          icon: Icons.local_shipping_outlined,
          rows: const [
            ('Highland Hauliers', 'Truck assigned · Coffee collection', 'Assigned'),
            ('County Fresh Movers', 'Vehicle requested · Produce delivery', 'Awaiting assignment'),
          ],
          onTap: () => _signIn(context, 'coordinate transport providers'),
        ),
        const SizedBox(height: 18),
        _section(
          context,
          title: 'Location tracking',
          subtitle: 'Tracking information is shown only when shared by an authorised driver.',
          icon: Icons.location_on_outlined,
          rows: const [
            ('Coffee collection vehicle', 'Last sample update · Nyeri route', 'Sample status'),
            ('Produce delivery vehicle', 'Tracking not yet shared', 'Not available'),
          ],
          onTap: () => _signIn(context, 'view authorised shipment tracking'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _signIn(context, 'create and assign shipments'),
          icon: const Icon(Icons.add),
          label: const Text('Create shipment'),
        ),
        const SizedBox(height: 8),
        Text(
          'All figures and shipment details above are illustrative. No live shipment, driver location or tracking history is exposed in guest mode.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _section(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required List<(String, String, String)> rows,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 3),
        Text(subtitle, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  leading: Icon(icon, color: theme.colorScheme.primary),
                  title: Text(rows[i].$1),
                  subtitle: Text(rows[i].$2),
                  trailing: Text(rows[i].$3,
                      style: theme.textTheme.labelSmall),
                  onTap: onTap,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
