import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:famhub_app/core/context_engine/providers/context_provider.dart';
import 'package:famhub_app/core/workspace/presentation/widgets/selected_workspace_only.dart';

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
              'id,provider_kind,display_name,description,'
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
            SelectedWorkspaceOnly(
              workspaceType: 'service_provider',
              child: _ProviderWorkspaceCard(
                entityId: ref.watch(contextProvider).entityId,
              ),
            ),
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
            const SizedBox(height: 20),
            _MyServiceRequestsWorkspace(profileId: ref.watch(contextProvider).profileId),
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
            if (verified) ...[
              const SizedBox(height: 12),
              _CreateServiceListingForm(provider: provider),
              const SizedBox(height: 12),
              _ProviderRequestsWorkspace(providerId: provider['id'].toString()),
            ],
          ],
        )),
      ],
    );
  }
}


/// Creates service listings in the canonical marketplace.listings table.
/// Entity and provider IDs are taken from the active verified provider profile;
/// taxonomy and location IDs are selected from canonical reference tables.
class _CreateServiceListingForm extends StatefulWidget {
  const _CreateServiceListingForm({required this.provider});
  final Map<String, dynamic> provider;

  @override
  State<_CreateServiceListingForm> createState() => _CreateServiceListingFormState();
}

class _CreateServiceListingFormState extends State<_CreateServiceListingForm> {
  final SupabaseClient _client = Supabase.instance.client;
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController(text: '0');
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _locations = [];
  String? _categoryId;
  String? _locationId;
  String _pricing = 'quote';
  String _funding = 'commercial';
  String _delivery = 'in_person';
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final domain = await _client.schema('core').from('domains')
          .select('id').eq('name', 'services').eq('is_active', true).maybeSingle();
      if (domain == null) throw Exception('Services taxonomy is unavailable');
      final results = await Future.wait([
        _client.schema('core').from('categories')
            .select('id,name').eq('domain_id', domain['id'])
            .eq('is_active', true).order('name').limit(200),
        _client.schema('core').from('locations')
            .select('id,name').eq('is_active', true)
            .order('name').limit(500),
      ]);
      if (!mounted) return;
      setState(() {
        _categories = (results[0] as List).cast<Map<String, dynamic>>();
        _locations = (results[1] as List).cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load service categories or locations. Please retry.';
        _loading = false;
      });
    }
  }

  Future<void> _publish() async {
    final title = _title.text.trim();
    if (title.length < 3 || _categoryId == null || _locationId == null) {
      setState(() => _error = 'Enter a title and choose a service category and location.');
      return;
    }
    final amount = double.tryParse(_price.text.trim());
    if (amount == null || amount < 0) {
      setState(() => _error = 'Enter a valid non-negative price.');
      return;
    }
    final freeOrSponsored = _pricing == 'free' || _funding != 'commercial';
    if (freeOrSponsored && amount != 0) {
      setState(() => _error = 'Free, sponsored and programme-supported services must be priced at zero.');
      return;
    }
    if (_pricing != 'quote' && _pricing != 'free' && amount <= 0) {
      setState(() => _error = 'Fixed and hourly services need a price greater than zero.');
      return;
    }
    if (_funding != 'commercial' && _pricing != 'free') {
      setState(() => _error = 'Non-commercial services must use the free pricing model.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      await _client.schema('marketplace').from('listings').insert({
        'entity_id': widget.provider['entity_id'],
        'title': title,
        'description': _description.text.trim().isEmpty ? null : _description.text.trim(),
        'price_per_unit': amount,
        'currency': 'KES',
        'location_id': _locationId,
        'status': 'active',
        'listing_type': 'service',
        'service_provider_id': widget.provider['id'],
        'service_category_id': _categoryId,
        'service_pricing_model': _pricing,
        'service_funding_type': _funding,
        'service_delivery_mode': _delivery,
        'variant_id': null,
        'stock_id': null,
        'quantity_offered': null,
      });
      if (!mounted) return;
      _title.clear();
      _description.clear();
      _price.text = '0';
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Service listing published to Vunio Marketplace and Extension Services.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        final raw = error.toString().toLowerCase();
        _error = raw.contains('row-level security') || raw.contains('permission')
            ? 'This Entity needs active selling permission to publish a service.'
            : 'The service could not be published. Check the details and try again.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 24),
        const Text('Publish a service',
            style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        TextField(
          controller: _title,
          enabled: !_saving,
          decoration: const InputDecoration(
            labelText: 'Service title',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 9),
        TextField(
          controller: _description,
          enabled: !_saving,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'What does this service include?',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 9),
        DropdownButtonFormField<String>(
          value: _categoryId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Canonical service category'),
          items: _categories.map((row) => DropdownMenuItem(
            value: row['id'].toString(),
            child: Text(row['name'].toString(), overflow: TextOverflow.ellipsis),
          )).toList(),
          onChanged: _saving ? null : (value) => setState(() => _categoryId = value),
        ),
        const SizedBox(height: 9),
        DropdownButtonFormField<String>(
          value: _locationId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Service location / coverage base'),
          items: _locations.map((row) => DropdownMenuItem(
            value: row['id'].toString(),
            child: Text(row['name'].toString(), overflow: TextOverflow.ellipsis),
          )).toList(),
          onChanged: _saving ? null : (value) => setState(() => _locationId = value),
        ),
        const SizedBox(height: 9),
        DropdownButtonFormField<String>(
          value: _pricing,
          decoration: const InputDecoration(labelText: 'Pricing model'),
          items: const [
            DropdownMenuItem(value: 'quote', child: Text('Request a quote')),
            DropdownMenuItem(value: 'fixed', child: Text('Fixed price')),
            DropdownMenuItem(value: 'hourly', child: Text('Hourly')),
            DropdownMenuItem(value: 'free', child: Text('Free')),
          ],
          onChanged: _saving || _funding != 'commercial' ? null : (value) => setState(() {
            _pricing = value ?? 'quote';
            if (_pricing == 'free') _price.text = '0';
          }),
        ),
        const SizedBox(height: 9),
        TextField(
          controller: _price,
          enabled: !_saving && _pricing != 'free' && _funding == 'commercial',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Price (KES; use 0 for quote/free)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 9),
        DropdownButtonFormField<String>(
          value: _funding,
          decoration: const InputDecoration(labelText: 'Funding'),
          items: const [
            DropdownMenuItem(value: 'commercial', child: Text('Commercial')),
            DropdownMenuItem(value: 'public_free', child: Text('Public free')),
            DropdownMenuItem(value: 'sponsored', child: Text('Sponsored')),
            DropdownMenuItem(value: 'programme_supported', child: Text('Programme supported')),
            DropdownMenuItem(value: 'community_supported', child: Text('Community supported')),
          ],
          onChanged: _saving ? null : (value) => setState(() {
            _funding = value ?? 'commercial';
            if (_funding != 'commercial') {
              _price.text = '0';
              _pricing = 'free';
            }
          }),
        ),
        const SizedBox(height: 9),
        DropdownButtonFormField<String>(
          value: _delivery,
          decoration: const InputDecoration(labelText: 'Delivery mode'),
          items: const [
            DropdownMenuItem(value: 'in_person', child: Text('In person')),
            DropdownMenuItem(value: 'remote', child: Text('Remote / online')),
            DropdownMenuItem(value: 'hybrid', child: Text('Hybrid')),
          ],
          onChanged: _saving ? null : (value) => setState(() => _delivery = value ?? 'in_person'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
        ],
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _saving ? null : _publish,
            icon: _saving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.publish),
            label: Text(_saving ? 'Publishing…' : 'Publish service listing'),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Published services appear in the shared Marketplace and Extension Services catalogue. '
          'The active Entity must have selling permission.',
          style: TextStyle(fontSize: 11, height: 1.4),
        ),
      ],
    );
  }
}


class _ProviderRequestsWorkspace extends StatefulWidget {
  const _ProviderRequestsWorkspace({required this.providerId});
  final String providerId;

  @override
  State<_ProviderRequestsWorkspace> createState() => _ProviderRequestsWorkspaceState();
}

class _ProviderRequestsWorkspaceState extends State<_ProviderRequestsWorkspace> {
  final SupabaseClient _client = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _ProviderRequestsWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.providerId != widget.providerId) _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final rows = await _client
          .from('service_requests')
          .select('id,listing_id,request_message,preferred_start_at,preferred_end_at,'
              'proposed_start_at,proposed_end_at,offered_price,agreed_price,currency,'
              'status,provider_message,created_at')
          .eq('provider_id', widget.providerId)
          .order('created_at', ascending: false)
          .limit(100);
      if (!mounted) return;
      setState(() {
        _requests = rows.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load provider requests. Check your Entity permissions and connection.';
        _loading = false;
      });
    }
  }

  Future<void> _respond(
    Map<String, dynamic> request,
    String action, {
    String? message,
    DateTime? startsAt,
    DateTime? endsAt,
    double? offeredPrice,
  }) async {
    try {
      await _client.rpc('respond_to_service_request', params: {
        'p_request_id': request['id'],
        'p_action': action,
        'p_message': message,
        'p_proposed_start_at': startsAt?.toUtc().toIso8601String(),
        'p_proposed_end_at': endsAt?.toUtc().toIso8601String(),
        'p_offered_price': offeredPrice,
      });
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(switch (action) {
          'accept' => 'Request accepted.',
          'decline' => 'Request declined.',
          'request_information' => 'More information requested.',
          _ => 'Proposal sent to the requester.',
        })),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your response could not be sent. Refresh and try again.')),
      );
    }
  }

  Future<void> _showMessageAction(Map<String, dynamic> request, String action) async {
    final controller = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(action == 'decline' ? 'Decline request' : 'Request more information'),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'Message to requester',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (message == null) return;
    await _respond(request, action, message: message.isEmpty ? null : message);
  }

  Future<void> _showProposal(Map<String, dynamic> request) async {
    final messageController = TextEditingController();
    final priceController = TextEditingController(
      text: request['offered_price']?.toString() ?? '',
    );
    DateTime? start;
    DateTime? end;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Propose an appointment'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: ctx,
                      firstDate: DateTime.now().add(const Duration(minutes: 5)),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      initialDate: DateTime.now().add(const Duration(days: 1)),
                    );
                    if (date != null) setDialogState(() {
                      start = DateTime(date.year, date.month, date.day, 9);
                      end = start!.add(const Duration(hours: 1));
                    });
                  },
                  icon: const Icon(Icons.calendar_today),
                  label: Text(start == null ? 'Choose date (default 9:00 AM)' :
                    '${start!.year}-${start!.month.toString().padLeft(2,'0')}-${start!.day.toString().padLeft(2,'0')}'),
                ),
                const SizedBox(height: 8),
                if (start != null)
                  OutlinedButton.icon(
                    onPressed: () async {
                      final time = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(start!));
                      if (time != null) setDialogState(() {
                        start = DateTime(start!.year,start!.month,start!.day,time.hour,time.minute);
                        end = start!.add(const Duration(hours: 1));
                      });
                    },
                    icon: const Icon(Icons.schedule),
                    label: Text('Start: ${TimeOfDay.fromDateTime(start!).format(ctx)} (1 hour)'),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: priceController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Offered price (KES; leave blank if not applicable)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: messageController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Message (optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: start == null ? null : () {
                final raw = priceController.text.trim();
                final price = raw.isEmpty ? null : double.tryParse(raw);
                if (raw.isNotEmpty && (price == null || price < 0)) return;
                Navigator.pop(ctx, {
                  'start': start, 'end': end, 'price': price,
                  'message': messageController.text.trim(),
                });
              },
              child: const Text('Send proposal'),
            ),
          ],
        ),
      ),
    );
    messageController.dispose();
    priceController.dispose();
    if (result == null) return;
    await _respond(
      request,
      'propose',
      message: (result['message'] as String).isEmpty ? null : result['message'] as String,
      startsAt: result['start'] as DateTime,
      endsAt: result['end'] as DateTime,
      offeredPrice: result['price'] as double?,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Expanded(child: Text('Incoming service requests',
              style: TextStyle(fontWeight: FontWeight.w700))),
          IconButton(onPressed: _loading ? null : _load,
              tooltip: 'Refresh requests', icon: const Icon(Icons.refresh)),
        ]),
        if (_loading)
          const Center(child: Padding(
            padding: EdgeInsets.all(12), child: CircularProgressIndicator(),
          ))
        else if (_error != null)
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))
        else if (_requests.isEmpty)
          const Text('No service requests yet. New requests will appear here.')
        else
          for (final request in _requests) _ProviderRequestCard(
            request: request,
            onAccept: () => _respond(request, 'accept'),
            onDecline: () => _showMessageAction(request, 'decline'),
            onInformation: () => _showMessageAction(request, 'request_information'),
            onPropose: () => _showProposal(request),
          ),
        const SizedBox(height: 16),
        _ProviderAppointmentsWorkspace(providerId: widget.providerId),
      ],
    );
  }
}

class _ProviderAppointmentsWorkspace extends StatefulWidget {
  const _ProviderAppointmentsWorkspace({required this.providerId});
  final String providerId;

  @override
  State<_ProviderAppointmentsWorkspace> createState() => _ProviderAppointmentsWorkspaceState();
}

class _ProviderAppointmentsWorkspaceState extends State<_ProviderAppointmentsWorkspace> {
  final SupabaseClient _client = Supabase.instance.client;
  bool _loading = true;
  List<Map<String, dynamic>> _appointments = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await _client
          .from('service_appointments')
          .select('id,service_request_id,starts_at,ends_at,delivery_mode,'
              'meeting_details,status,location_id')
          .eq('provider_id', widget.providerId)
          .order('starts_at')
          .limit(100);
      if (!mounted) return;
      setState(() {
        _appointments = rows.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _complete(Map<String, dynamic> appointment) async {
    try {
      await _client.rpc('complete_service_request', params: {
        'p_request_id': appointment['service_request_id'],
      });
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Service marked as completed.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not complete this service. Confirm it is scheduled and try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final upcoming = _appointments.where((a) => a['status'] == 'confirmed').toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Expanded(child: Text('Appointments',
              style: TextStyle(fontWeight: FontWeight.w700))),
          IconButton(
            onPressed: _loading ? null : _load,
            tooltip: 'Refresh appointments',
            icon: const Icon(Icons.refresh),
          ),
        ]),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(10),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (upcoming.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No confirmed appointments yet.'),
          )
        else
          for (final appointment in upcoming)
            Card(
              margin: const EdgeInsets.only(top: 8),
              child: ListTile(
                leading: const Icon(Icons.event_available_outlined),
                title: Text(DateTime.parse(appointment['starts_at'].toString())
                    .toLocal().toString().substring(0, 16)),
                subtitle: Text(
                  '${appointment['delivery_mode']} · Ends ${DateTime.parse(appointment['ends_at'].toString()).toLocal().toString().substring(0, 16)}'
                  '${appointment['meeting_details'] == null ? '' : '\n${appointment['meeting_details']}'}',
                ),
                isThreeLine: appointment['meeting_details'] != null,
                trailing: IconButton(
                  tooltip: 'Mark service completed',
                  onPressed: () => _complete(appointment),
                  icon: const Icon(Icons.task_alt),
                ),
              ),
            ),
      ],
    );
  }
}

class _ProviderRequestCard extends StatelessWidget {
  const _ProviderRequestCard({
    required this.request,
    required this.onAccept,
    required this.onDecline,
    required this.onInformation,
    required this.onPropose,
  });

  final Map<String, dynamic> request;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onInformation;
  final VoidCallback onPropose;

  @override
  Widget build(BuildContext context) {
    final status = request['status']?.toString() ?? 'submitted';
    final actionable = status == 'submitted' || status == 'information_requested';
    final created = DateTime.tryParse(request['created_at']?.toString() ?? '')?.toLocal();
    final offered = request['offered_price'];
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.inbox_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text('Request · ${status.replaceAll('_', ' ')}',
                  style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
            if (created != null) ...[
              const SizedBox(height: 3),
              Text('Received: ${created.toString().substring(0, 16)}',
                  style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 8),
            Text(request['request_message']?.toString() ?? ''),
            if (request['provider_message'] != null) ...[
              const SizedBox(height: 6),
              Text('Your last message: ${request['provider_message']}',
                  style: Theme.of(context).textTheme.bodySmall),
            ],
            if (request['proposed_start_at'] != null)
              Text('Proposed: ${DateTime.parse(request['proposed_start_at'].toString()).toLocal()}'),
            if (offered != null) Text('Offered: KES $offered'),
            if (actionable) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 6, children: [
                OutlinedButton(onPressed: onInformation, child: const Text('Ask for details')),
                OutlinedButton(onPressed: onPropose, child: const Text('Propose time / price')),
                OutlinedButton(onPressed: onDecline, child: const Text('Decline')),
                FilledButton(onPressed: onAccept, child: const Text('Accept')),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}


class _MyServiceRequestsWorkspace extends StatefulWidget {
  const _MyServiceRequestsWorkspace({required this.profileId});
  final String? profileId;

  @override
  State<_MyServiceRequestsWorkspace> createState() => _MyServiceRequestsWorkspaceState();
}

class _MyServiceRequestsWorkspaceState extends State<_MyServiceRequestsWorkspace> {
  final SupabaseClient _client = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _MyServiceRequestsWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profileId != widget.profileId) _load();
  }

  Future<void> _load() async {
    if (widget.profileId == null) {
      if (mounted) setState(() { _requests = []; _loading = false; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final rows = await _client
          .from('service_requests')
          .select('id,listing_id,request_message,status,provider_message,'
              'proposed_start_at,proposed_end_at,offered_price,agreed_price,currency,created_at')
          .eq('requester_profile_id', widget.profileId!)
          .order('created_at', ascending: false)
          .limit(50);
      if (!mounted) return;
      setState(() {
        _requests = rows.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Your service requests could not be loaded. Please refresh.';
        _loading = false;
      });
    }
  }

  Future<void> _confirm(Map<String, dynamic> request) async {
    DateTime? start = request['proposed_start_at'] == null
        ? null
        : DateTime.tryParse(request['proposed_start_at'].toString())?.toLocal();
    DateTime? end = request['proposed_end_at'] == null
        ? null
        : DateTime.tryParse(request['proposed_end_at'].toString())?.toLocal();
    final selected = await showDialog<DateTimeRange>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Confirm service appointment'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(start == null
                  ? 'Choose a suitable appointment date and time.'
                  : 'The provider proposed the time below. You can adjust it before confirming.'),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today),
                label: Text(start == null
                    ? 'Choose date'
                    : '${start!.year}-${start!.month.toString().padLeft(2,'0')}-${start!.day.toString().padLeft(2,'0')}'),
                onPressed: () async {
                  final date = await showDatePicker(
                    context: ctx,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                    initialDate: start != null && start!.isAfter(DateTime.now())
                        ? start!
                        : DateTime.now().add(const Duration(days: 1)),
                  );
                  if (date != null) setDialogState(() {
                    start = DateTime(date.year,date.month,date.day,9);
                    end = start!.add(const Duration(hours: 1));
                  });
                },
              ),
              if (start != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.schedule),
                  label: Text(TimeOfDay.fromDateTime(start!).format(ctx)),
                  onPressed: () async {
                    final time = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.fromDateTime(start!),
                    );
                    if (time != null) setDialogState(() {
                      start = DateTime(start!.year,start!.month,start!.day,time.hour,time.minute);
                      end = start!.add(const Duration(hours: 1));
                    });
                  },
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: start == null || start!.isBefore(DateTime.now())
                  ? null
                  : () => Navigator.pop(ctx, DateTimeRange(start: start!, end: end!)),
              child: const Text('Confirm appointment'),
            ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    try {
      await _client.rpc('confirm_service_request', params: {
        'p_request_id': request['id'],
        'p_starts_at': selected.start.toUtc().toIso8601String(),
        'p_ends_at': selected.end.toUtc().toIso8601String(),
        'p_agreed_price': request['offered_price'],
        'p_location_id': null,
      });
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Appointment confirmed with the provider.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Appointment could not be confirmed. Check the provider’s price offer and proposed time.')),
      );
    }
  }

  Future<void> _withdraw(Map<String, dynamic> request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Withdraw service request?'),
        content: const Text('The provider will no longer be able to proceed with this request.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep request')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Withdraw')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _client.rpc('withdraw_service_request', params: {
        'p_request_id': request['id'],
        'p_reason': 'Withdrawn by requester',
      });
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This request can no longer be withdrawn.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Expanded(child: Text('My service requests',
                  style: TextStyle(fontWeight: FontWeight.w700))),
              IconButton(onPressed: _loading ? null : _load,
                  tooltip: 'Refresh my requests', icon: const Icon(Icons.refresh)),
            ]),
            if (widget.profileId == null)
              const Text('Sign in to track service requests.')
            else if (_loading)
              const Center(child: Padding(
                padding: EdgeInsets.all(10), child: CircularProgressIndicator(),
              ))
            else if (_error != null)
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))
            else if (_requests.isEmpty)
              const Text('Requests you send to providers will appear here.')
            else
              for (final request in _requests) _MyServiceRequestCard(
                request: request,
                onConfirm: () => _confirm(request),
                onWithdraw: () => _withdraw(request),
              ),
          ],
        ),
      ),
    );
  }
}

class _MyServiceRequestCard extends StatelessWidget {
  const _MyServiceRequestCard({
    required this.request,
    required this.onConfirm,
    required this.onWithdraw,
  });
  final Map<String, dynamic> request;
  final VoidCallback onConfirm;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    final status = request['status']?.toString() ?? 'submitted';
    final canConfirm = status == 'proposed' || status == 'accepted';
    final canWithdraw = ['submitted','information_requested','proposed','accepted'].contains(status);
    final price = request['offered_price'] ?? request['agreed_price'];
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Request · ${status.replaceAll('_',' ')}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 5),
            Text(request['request_message']?.toString() ?? ''),
            if (request['provider_message'] != null) ...[
              const SizedBox(height: 5),
              Text('Provider: ${request['provider_message']}'),
            ],
            if (request['proposed_start_at'] != null)
              Text('Proposed time: ${DateTime.parse(request['proposed_start_at'].toString()).toLocal()}'),
            if (price != null) Text('Price offered/agreed: ${request['currency']} $price'),
            if (canConfirm || canWithdraw) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                if (canConfirm)
                  FilledButton(onPressed: onConfirm, child: const Text('Confirm appointment')),
                if (canWithdraw)
                  TextButton(onPressed: onWithdraw, child: const Text('Withdraw')),
              ]),
            ],
          ],
        ),
      ),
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
