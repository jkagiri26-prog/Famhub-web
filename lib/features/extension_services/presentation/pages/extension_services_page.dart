import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:famhub_app/core/context_engine/providers/context_provider.dart';

import 'package:famhub_app/features/farm_management/presentation/pages/farmer_advisor_page.dart';
import 'package:famhub_app/shared/layouts/responsive_wrappers_widget.dart';
import 'package:famhub_app/shared/widgets/headers/module_header_widget.dart';
import 'package:famhub_app/shared/widgets/headers/section_header_widget.dart';

/// Extension Services is a discovery and request surface over the shared
/// marketplace listings and the verified Entity-backed provider directory.
/// It deliberately does not create a second service catalogue.
class ExtensionServicesPage extends ConsumerStatefulWidget {
  const ExtensionServicesPage({super.key});

  @override
  ConsumerState<ExtensionServicesPage> createState() => _ExtensionServicesPageState();
}

class _ExtensionServicesPageState extends ConsumerState<ExtensionServicesPage> {
  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _searchController = TextEditingController();

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _providers = [];
  List<Map<String, dynamic>> _listings = [];
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadDirectory();
    _searchController.addListener(() {
      if (mounted) setState(() => _query = _searchController.text.trim());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadDirectory() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _client
            .from('service_provider_directory')
            .select(
              'id,provider_kind,display_name,description,
              'public_email,public_phone,public_website,verification_status,'
              'lifecycle_status,verified_at',
            )
            .order('display_name')
            .limit(100),
        _client
            .schema('marketplace')
            .from('listings')
            .select(
              'id,title,description,price_per_unit,currency,'
              'service_provider_id,service_pricing_model,service_funding_type,'
              'service_delivery_mode,service_duration_minutes,created_at',
            )
            .eq('listing_type', 'service')
            .eq('status', 'active')
            .isFilter('deleted_at', null)
            .order('created_at', ascending: false)
            .limit(100),
      ]);

      if (!mounted) return;
      setState(() {
        _providers = (results[0] as List)
            .cast<Map<String, dynamic>>();
        _listings = (results[1] as List)
            .cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(error);
        _loading = false;
      });
    }
  }

  String _friendlyError(Object error) {
    final raw = error.toString();
    if (raw.toLowerCase().contains('schema cache') ||
        raw.toLowerCase().contains('not found')) {
      return 'The services directory is not available through the app API yet. '
          'Please refresh later or contact Vunio support.';
    }
    return 'We could not load extension services. Check your connection and try again.';
  }

  List<Map<String, dynamic>> get _visibleListings {
    final providerIds = _providers.map((p) => p['id'].toString()).toSet();
    final q = _query.toLowerCase();
    return _listings.where((listing) {
      final providerId = listing['service_provider_id']?.toString();
      if (providerId == null || !providerIds.contains(providerId)) return false;
      if (q.isEmpty) return true;
      final provider = _providerFor(providerId);
      final haystack = [
        listing['title'],
        listing['description'],
        provider?['display_name'],
        provider?['description'],
      ].whereType<Object>().join(' ').toLowerCase();
      return haystack.contains(q);
    }).toList();
  }

  Map<String, dynamic>? _providerFor(String? id) {
    if (id == null) return null;
    for (final provider in _providers) {
      if (provider['id']?.toString() == id) return provider;
    }
    return null;
  }

  void _openAiDoctor() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const FarmerAdvisorPage(
          initialRoute: '/ai-assistant',
        ),
      ),
    );
  }

  Future<void> _requestService(Map<String, dynamic> listing) async {
    if (_client.auth.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to request this service.')),
      );
      return;
    }

    final messageController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final message = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Request: ${listing['title'] ?? 'Service'}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: messageController,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 5000,
            decoration: const InputDecoration(
              labelText: 'What help do you need?',
              hintText: 'Describe the farm, crop, livestock or service issue.',
              border: OutlineInputBorder(),
            ),
            validator: (value) => (value == null || value.trim().length < 5)
                ? 'Please enter at least 5 characters.'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, messageController.text.trim());
              }
            },
            child: const Text('Send request'),
          ),
        ],
      ),
    );
    messageController.dispose();
    if (message == null || !mounted) return;

    try {
      await _client.rpc(
        'create_service_request',
        params: {
          'p_listing_id': listing['id'],
          'p_message': message,
          'p_requester_entity_id': null,
          'p_location_id': null,
          'p_preferred_start_at': null,
          'p_preferred_end_at': null,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your service request has been sent to the provider.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final text = error.toString().toLowerCase().contains('authentication')
          ? 'Please sign in again to send a service request.'
          : 'The request could not be sent. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(text)),
      );
    }
  }

  String _priceLabel(Map<String, dynamic> listing) {
    final model = listing['service_pricing_model']?.toString();
    if (model == 'free') return 'Free';
    if (model == 'quote') return 'Request a quote';
    final price = listing['price_per_unit'];
    final amount = price is num
        ? price.toStringAsFixed(price % 1 == 0 ? 0 : 2)
        : 'Price on request';
    final currency = listing['currency']?.toString() ?? 'KES';
    return model == 'hourly'
        ? '$currency $amount / hour'
        : '$currency $amount';
  }

  IconData _deliveryIcon(String? mode) => switch (mode) {
        'remote' => Icons.wifi_outlined,
        'hybrid' => Icons.sync_alt,
        _ => Icons.place_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final visible = _visibleListings;
    return ResponsiveWrapper(
      child: RefreshIndicator(
        onRefresh: _loadDirectory,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            const ModuleHeaderWidget(
              title: 'Extension Services',
              subtitle: 'Find trusted agricultural expertise and practical support',
              trailingIcon: Icons.support_agent_outlined,
            ),
            const SizedBox(height: 16),
            _AiDoctorCard(onTap: _openAiDoctor),
            const SizedBox(height: 20),
            _ProviderWorkspaceCard(entityId: ref.watch(contextProvider).entityId),
            const SizedBox(height: 24),
            const SectionHeaderWidget(title: 'Find an expert or service'),
            const SizedBox(height: 10),
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search services, experts or institutions',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: _searchController.clear,
                        icon: const Icon(Icons.close),
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _LoadError(message: _error!, onRetry: _loadDirectory)
            else if (visible.isEmpty)
              _EmptyDirectory(hasProviders: _providers.isNotEmpty)
            else ...[
              Text(
                '${visible.length} available service${visible.length == 1 ? '' : 's'}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 10),
              for (final listing in visible)
                _ServiceListingCard(
                  listing: listing,
                  provider: _providerFor(
                    listing['service_provider_id']?.toString(),
                  ),
                  priceLabel: _priceLabel(listing),
                  deliveryIcon: _deliveryIcon(
                    listing['service_delivery_mode']?.toString(),
                  ),
                  onRequest: () => _requestService(listing),
                ),
            ],
            const SizedBox(height: 24),
            const SectionHeaderWidget(title: 'Areas of support'),
            const SizedBox(height: 10),
            const Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SupportChip(icon: Icons.grass_outlined, label: 'Crop production'),
                _SupportChip(icon: Icons.pets_outlined, label: 'Livestock'),
                _SupportChip(icon: Icons.science_outlined, label: 'Soil and water'),
                _SupportChip(icon: Icons.school_outlined, label: 'Training'),
                _SupportChip(icon: Icons.agriculture_outlined, label: 'Farm visits'),
                _SupportChip(icon: Icons.business_outlined, label: 'Agribusiness'),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'Provider credentials are shown only when verified. For severe or '
              'fast-worsening animal illness, suspected poisoning, difficult '
              'births or a serious crop outbreak, contact an appropriate '
              'qualified professional promptly.',
              style: TextStyle(fontSize: 12, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}


/// Provider self-service is scoped to the currently active, authorized Entity.
/// The database remains authoritative for entity membership and verification.
class _ProviderWorkspaceCard extends StatefulWidget {
  const _ProviderWorkspaceCard({required this.entityId});
  final String? entityId;

  @override
  State<_ProviderWorkspaceCard> createState() => _ProviderWorkspaceCardState();
}

class _ProviderWorkspaceCardState extends State<_ProviderWorkspaceCard> {
  final SupabaseClient _client = Supabase.instance.client;
  final _name = TextEditingController();
  final _description = TextEditingController();
  String _kind = 'individual';
  Map<String, dynamic>? _provider;
  bool _loading = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _ProviderWorkspaceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entityId != widget.entityId) _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final entityId = widget.entityId;
    if (entityId == null || entityId.isEmpty) {
      if (mounted) setState(() { _provider = null; _loading = false; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final row = await _client
          .from('service_provider_workspace')
          .select('id,entity_id,provider_kind,display_name,description,'
              'verification_status,lifecycle_status,submitted_at,verified_at')
          .eq('entity_id', entityId)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _provider = row;
        if (row != null) {
          _kind = row['provider_kind']?.toString() ?? 'individual';
          _name.text = row['display_name']?.toString() ?? '';
          _description.text = row['description']?.toString() ?? '';
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load this Entity’s provider profile.';
        _loading = false;
      });
    }
  }

  Future<void> _saveAndSubmit() async {
    final entityId = widget.entityId;
    final name = _name.text.trim();
    if (entityId == null || entityId.isEmpty) {
      setState(() => _error = 'Choose an authorized Entity context first.');
      return;
    }
    if (name.length < 2) {
      setState(() => _error = 'Enter a provider or institution name.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      String providerId;
      if (_provider == null) {
        final result = await _client.rpc(
          'register_service_provider',
          params: {
            'p_entity_id': entityId,
            'p_provider_kind': _kind,
            'p_display_name': name,
            'p_description': _description.text.trim().isEmpty
                ? null
                : _description.text.trim(),
          },
        );
        providerId = result.toString();
      } else {
        providerId = _provider!['id'].toString();
      }

      if (_provider != null &&
          _provider!['lifecycle_status']?.toString() == 'draft') {
        await _client
            .from('service_provider_workspace')
            .update({
              'provider_kind': _kind,
              'display_name': name,
              'description': _description.text.trim().isEmpty
                  ? null
                  : _description.text.trim(),
            })
            .eq('id', providerId);
      }
      if (_provider == null ||
          _provider!['lifecycle_status']?.toString() == 'draft') {
        await _client.rpc(
          'submit_service_provider',
          params: {'p_provider_id': providerId},
        );
      }
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Provider profile submitted for Vunio verification.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().toLowerCase().contains('duplicate')
            ? 'A provider profile already exists for this Entity. Refresh to load it.'
            : 'We could not submit the provider profile. Check your Entity permissions and try again.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entityId = widget.entityId;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.business_center_outlined),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Services workspace',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: 'Refresh provider profile',
                onPressed: _loading || entityId == null ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
            ]),
            const SizedBox(height: 4),
            const Text(
              'Register your active Entity as an agricultural service provider, '
              'institution or independent expert.',
              style: TextStyle(fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 12),
            if (entityId == null || entityId.isEmpty)
              const Text('Select an authorized Entity workspace to manage its provider profile.')
            else if (_loading)
              const Center(child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              ))
            else if (_provider != null &&
                _provider!['lifecycle_status']?.toString() != 'draft')
              _ProviderStatus(provider: _provider!)
            else ...[
              DropdownButtonFormField<String>(
                value: _kind,
                decoration: const InputDecoration(labelText: 'Provider type'),
                items: const [
                  DropdownMenuItem(value: 'individual', child: Text('Individual expert')),
                  DropdownMenuItem(value: 'organisation', child: Text('Organisation / business')),
                  DropdownMenuItem(value: 'institution', child: Text('Institution / programme')),
                ],
                onChanged: _saving ? null : (value) {
                  if (value != null) setState(() => _kind = value);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _name,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Public provider name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _description,
                enabled: !_saving,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'About your services',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _saveAndSubmit,
                  icon: _saving
                      ? const SizedBox(width: 16, height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.verified_user_outlined),
                  label: Text(_saving ? 'Submitting…' : 'Submit provider profile'),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              )),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProviderStatus extends StatelessWidget {
  const _ProviderStatus({required this.provider});
  final Map<String, dynamic> provider;

  @override
  Widget build(BuildContext context) {
    final lifecycle = provider['lifecycle_status']?.toString() ?? 'draft';
    final verification = provider['verification_status']?.toString() ?? 'pending';
    final verified = verification == 'verified' && lifecycle == 'active';
    final message = verified
        ? 'Your provider profile is verified and active. You can now publish service listings.'
        : lifecycle == 'submitted'
            ? 'Your profile has been submitted and is awaiting Vunio verification. Service listings become publicly visible after approval.'
            : 'Your provider profile is saved as a draft.';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(verified ? Icons.verified : Icons.hourglass_top,
            color: verified ? Colors.green : Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(provider['display_name']?.toString() ?? 'Provider profile',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(message, style: const TextStyle(fontSize: 12, height: 1.4)),
          ],
        )),
      ],
    );
  }
}

class _AiDoctorCard extends StatelessWidget {
  const _AiDoctorCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 25,
                child: Icon(Icons.medical_information_outlined, size: 27),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ask Vunio AI Agricultural Doctor',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    SizedBox(height: 4),
                    Text(
                      'Get immediate guidance on crops, livestock and farm problems.',
                      style: TextStyle(fontSize: 12, height: 1.4),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServiceListingCard extends StatelessWidget {
  const _ServiceListingCard({
    required this.listing,
    required this.provider,
    required this.priceLabel,
    required this.deliveryIcon,
    required this.onRequest,
  });

  final Map<String, dynamic> listing;
  final Map<String, dynamic>? provider;
  final String priceLabel;
  final IconData deliveryIcon;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final providerName = provider?['display_name']?.toString() ?? 'Verified provider';
    final kind = provider?['provider_kind']?.toString();
    final description = listing['description']?.toString();
    final duration = listing['service_duration_minutes'];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(child: Icon(Icons.support_agent_outlined)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing['title']?.toString() ?? 'Agricultural service',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(providerName,
                          style: theme.textTheme.bodySmall),
                      if (kind != null)
                        Text(
                          switch (kind) {
                            'institution' => 'Institution',
                            'organisation' => 'Organisation',
                            _ => 'Individual provider',
                          },
                          style: theme.textTheme.labelSmall,
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.verified, color: Colors.green, size: 19),
              ],
            ),
            if (description != null && description.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(description, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 14,
              runSpacing: 8,
              children: [
                Text(priceLabel,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(deliveryIcon, size: 15),
                    const SizedBox(width: 4),
                    Text(
                      listing['service_delivery_mode']?.toString() == 'remote'
                          ? 'Remote'
                          : listing['service_delivery_mode']?.toString() == 'hybrid'
                              ? 'Hybrid'
                              : 'In person',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                if (duration is num)
                  Text('${duration.toInt()} min',
                      style: theme.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                onPressed: onRequest,
                child: const Text('Request service'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportChip extends StatelessWidget {
  const _SupportChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Chip(
        avatar: Icon(icon, size: 17),
        label: Text(label),
      );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.cloud_off_outlined, size: 36),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      );
}

class _EmptyDirectory extends StatelessWidget {
  const _EmptyDirectory({required this.hasProviders});
  final bool hasProviders;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Column(
          children: [
            const Icon(Icons.search_off_outlined, size: 38),
            const SizedBox(height: 8),
            Text(
              hasProviders
                  ? 'No active service listings are available yet.'
                  : 'No verified service providers have published their profiles yet.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            const Text(
              'Check again later as providers join Vunio.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      );
}
