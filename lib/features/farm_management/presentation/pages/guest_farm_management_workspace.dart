import 'package:flutter/material.dart';

/// Read-only Farm Management workspace for anonymous visitors.
///
/// Uses illustrative local sample data only. It deliberately does not watch
/// authenticated farm providers or call any backend repository.
class GuestFarmManagementWorkspace extends StatelessWidget {
  const GuestFarmManagementWorkspace({super.key});

  static const _tabs = <String>[
    'Overview',
    'My Farms',
    'Crops',
    'Livestock',
    'Activity Logs',
    'Reports',
  ];

  IconData _tabIcon(int index) => switch (index) {
        0 => Icons.dashboard,
        1 => Icons.agriculture,
        2 => Icons.eco,
        3 => Icons.pets,
        4 => Icons.list_alt,
        5 => Icons.description,
        _ => Icons.circle_outlined,
      };

  void _promptSignIn(BuildContext context, [String action = 'save changes']) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.lock_outline),
        title: const Text('Sign in to continue'),
        content: Text(
          'You are exploring Farm Management with sample data. '
          'Sign in to $action and manage your own farm records.',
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
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Farm Management',
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Explore the farm workspace using sample data.',
                    style: theme.textTheme.bodySmall),
                const SizedBox(height: 10),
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
                        child: Text('Guest preview · Sample data only',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      TextButton(
                        onPressed: () => _promptSignIn(context, 'create and save farm records'),
                        child: const Text('Sign in'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: theme.scaffoldBackgroundColor,
            child: TabBar(
              isScrollable: true,
              indicatorColor: theme.colorScheme.primary,
              labelColor: theme.colorScheme.primary,
              unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
              labelStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              tabs: [
                for (var i = 0; i < _tabs.length; i++)
                  Tab(
                    icon: Icon(_tabIcon(i), size: 18),
                    text: _tabs[i],
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(
              children: [
                _overview(context),
                _farmList(context),
                _recordList(context, 'Crops', Icons.eco_outlined, const [
                  ('Coffee', '1.2 acres · Flowering', 'Last updated: 3 days ago'),
                  ('Maize', '0.5 acres · Vegetative', 'Last updated: 1 week ago'),
                  ('Beans', '0.2 acres · Growing', 'Last updated: 5 days ago'),
                ]),
                _recordList(context, 'Livestock', Icons.pets_outlined, const [
                  ('Dairy cattle', '3 animals · 2 lactating', 'Health check: 12 Dec'),
                  ('Indigenous chicken', '18 birds', 'Last updated: 10 Dec'),
                ]),
                _recordList(context, 'Recent activities', Icons.event_note_outlined, const [
                  ('Applied organic manure', 'Coffee block A', '15 Dec 2026'),
                  ('Pruned coffee bushes', 'Coffee block A', '12 Dec 2026'),
                  ('Vaccinated poultry', 'Poultry unit', '10 Dec 2026'),
                ]),
                _reports(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _overview(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionTitle(context, 'Sample farm overview', 'Kijani Demonstration Farm · Nyeri County'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: const [
            _MetricCard(label: 'Farm area', value: '1.9 acres', icon: Icons.landscape_outlined),
            _MetricCard(label: 'Active crops', value: '3', icon: Icons.eco_outlined),
            _MetricCard(label: 'Livestock', value: '21', icon: Icons.pets_outlined),
            _MetricCard(label: 'Activities', value: '8 this month', icon: Icons.event_note_outlined),
          ],
        ),
        const SizedBox(height: 18),
        _panel(
          context,
          title: 'Farm selector',
          child: Column(
            children: [
              _FarmRow(name: 'Kijani Demonstration Farm', location: 'Nyeri · 1.9 acres', selected: true, onTap: () => _promptSignIn(context, 'open your farm workspace')),
              Divider(height: 1),
              _FarmRow(name: 'Riverbend Demo Plot', location: 'Kirinyaga · 0.8 acres', onTap: () => _promptSignIn(context, 'switch farms')),
              Divider(height: 1),
              _FarmRow(name: 'Greenview Sample Farm', location: 'Murang’a · 2.4 acres', onTap: () => _promptSignIn(context, 'switch farms')),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _panel(
          context,
          title: 'Recent farm activity',
          child: Column(
            children: [
              _ActivityRow(title: 'Applied organic manure', subtitle: 'Coffee block A · 15 Dec', onTap: () => _promptSignIn(context, 'open your activity record')),
              _ActivityRow(title: 'Pruned coffee bushes', subtitle: 'Coffee block A · 12 Dec', onTap: () => _promptSignIn(context, 'open your activity record')),
              _ActivityRow(title: 'Vaccinated poultry', subtitle: 'Poultry unit · 10 Dec', onTap: () => _promptSignIn(context, 'open your activity record')),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _actionButton(context, 'Add farm activity', Icons.add, 'record a farm activity'),
      ],
    );
  }

  Widget _farmList(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionTitle(context, 'My Farms', 'Switch between farms and explore their structure.'),
        const SizedBox(height: 12),
        _panel(context, title: 'Registered farms', child: Column(children: [
          _FarmRow(name: 'Kijani Demonstration Farm', location: 'Nyeri · 1.9 acres', selected: true, onTap: () => _promptSignIn(context, 'open your farm workspace')),
          const Divider(height: 1),
          _FarmRow(name: 'Riverbend Demo Plot', location: 'Kirinyaga · 0.8 acres', onTap: () => _promptSignIn(context, 'switch farms')),
          const Divider(height: 1),
          _FarmRow(name: 'Greenview Sample Farm', location: 'Murang’a · 2.4 acres', onTap: () => _promptSignIn(context, 'switch farms')),
        ])),
        const SizedBox(height: 14),
        _panel(context, title: 'Selected farm structure', child: Column(children: [
          _ActivityRow(title: 'Coffee block A', subtitle: '0.8 acres · 420 plants', onTap: () => _promptSignIn(context, 'open field details')),
          _ActivityRow(title: 'Maize field B', subtitle: '0.5 acres · 2 crop records', onTap: () => _promptSignIn(context, 'open field details')),
          _ActivityRow(title: 'Poultry unit', subtitle: 'Housing · 18 birds', onTap: () => _promptSignIn(context, 'open livestock details')),
        ])),
        const SizedBox(height: 14),
        _actionButton(context, 'Create a farm', Icons.add, 'create a farm'),
      ],
    );
  }

  Widget _recordList(BuildContext context, String heading, IconData icon,
      List<(String, String, String)> records) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionTitle(context, heading, 'Illustrative records from the demonstration farm.'),
        const SizedBox(height: 12),
        _panel(context, title: 'Sample $heading', child: Column(children: [
          for (var i = 0; i < records.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(child: Icon(icon, size: 20)),
              title: Text(records[i].$1),
              subtitle: Text('${records[i].$2}\n${records[i].$3}'),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _promptSignIn(context, 'open and manage your own $heading records'),
            ),
          ],
        ])),
        const SizedBox(height: 14),
        _actionButton(context, 'Add $heading record', Icons.add, 'add a $heading record'),
      ],
    );
  }

  Widget _reports(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionTitle(context, 'Reports & Insights', 'A sample snapshot of farm performance.'),
        const SizedBox(height: 12),
        _panel(context, title: 'Production summary', child: Column(children: [
          _ActivityRow(title: 'Coffee harvest', subtitle: 'Estimated 185 kg · Current season', onTap: () => _promptSignIn(context, 'open production details')),
          _ActivityRow(title: 'Maize harvest', subtitle: 'Estimated 6 bags · Current season', onTap: () => _promptSignIn(context, 'open production details')),
          _ActivityRow(title: 'Egg production', subtitle: '42 trays · This month', onTap: () => _promptSignIn(context, 'open production details')),
        ])),
        const SizedBox(height: 14),
        _actionButton(context, 'Generate report', Icons.assessment_outlined, 'generate and save a report'),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String title, String subtitle) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      ]);

  Widget _panel(BuildContext context, {required String title, required Widget child}) =>
      Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            child,
          ]),
        ),
      );

  Widget _actionButton(BuildContext context, String label, IconData icon, String action) =>
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => _promptSignIn(context, action),
          icon: Icon(icon),
          label: Text(label),
        ),
      );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: (MediaQuery.sizeOf(context).width - 42) / 2,
    child: Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 8),
          Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    ),
  );
}

class _FarmRow extends StatelessWidget {
  const _FarmRow({required this.name, required this.location, this.selected = false, this.onTap});
  final String name;
  final String location;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(Icons.agriculture_outlined, color: selected ? Colors.green : null),
    title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(location),
    onTap: onTap,
    trailing: selected ? const Chip(label: Text('Selected')) : const Icon(Icons.chevron_right),
  );
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.title, required this.subtitle, this.onTap});
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.check_circle_outline, color: Colors.green),
    title: Text(title),
    subtitle: Text(subtitle),
    onTap: onTap,
  );
}
