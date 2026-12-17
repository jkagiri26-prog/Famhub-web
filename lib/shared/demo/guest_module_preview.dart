import 'package:flutter/material.dart';

/// Read-only sample content shown to visitors who are exploring Vunio
/// without signing in. It never loads or mutates account or backend data.
class GuestModulePreview extends StatelessWidget {
  const GuestModulePreview({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.sections,
    this.notice =
        'Preview information only. Sign in to access your own records and protected actions.',
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<GuestPreviewSection> sections;
  final String notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(
          children: [
            Icon(icon, size: 26, color: theme.colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.visibility_outlined,
                  size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 9),
              Expanded(
                child: Text('Guest preview · Sample information',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final section in sections) ...[
          Text(section.title,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < section.items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    dense: true,
                    leading: Icon(section.icon, color: theme.colorScheme.primary),
                    title: Text(section.items[i],
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        Text(notice,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

class GuestPreviewSection {
  const GuestPreviewSection({
    required this.title,
    required this.items,
    this.icon = Icons.check_circle_outline,
  });

  final String title;
  final List<String> items;
  final IconData icon;
}
