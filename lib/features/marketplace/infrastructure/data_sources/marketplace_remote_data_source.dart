/// ============================================================
/// MARKETPLACE — REMOTE DATA SOURCE
/// ============================================================
///
/// Responsible for Supabase communication.
/// Extracted from MarketplaceService per architecture standard:
///   Domain → RepositoryImpl → DataSource → Supabase
/// ============================================================
library;

import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/contact_unlock_payment.dart';
import '../../domain/models/listing_edit_changes.dart';
import '../../domain/models/listing_specification.dart';
import '../../domain/utils/seller_identity.dart';

/// Serializes [changes] into the exact whitelisted JSONB payload accepted by
/// `marketplace.update_listing`.
///
/// Only the editable fields can ever appear:
///   title, description, price_per_unit, currency,
///   quantity_offered, unit_id
/// Nothing else (images, status, ids, promotion fields, timestamps) can be
/// produced, because [ListingEditChanges] cannot even carry them.
/// A description that was intentionally cleared serializes as `null`.
Map<String, dynamic> editableListingChangesPayload(ListingEditChanges changes) {
  final payload = <String, dynamic>{};
  if (changes.title != null) payload['title'] = changes.title;
  if (changes.descriptionChanged) {
    payload['description'] = changes.description;
  }
  if (changes.pricePerUnit != null) {
    payload['price_per_unit'] = changes.pricePerUnit;
  }
  if (changes.currency != null) payload['currency'] = changes.currency;
  if (changes.quantityOffered != null) {
    payload['quantity_offered'] = changes.quantityOffered;
  }
  if (changes.unitId != null) payload['unit_id'] = changes.unitId;
  return payload;
}

/// Remote data source for marketplace listings.
///
/// Handles all Supabase queries for `marketplace.listings`.
///
/// RELATIONSHIP POLICY (audit — Dec 2026):
///   The authoritative FK contract is:
///     unit_id     → core.units.id            (fk_listing_unit)
///     location_id → core.locations.id        (fk_listing_location)
///     variant_id  → core.item_variants.id    (listings_variant_id_fkey)
///     entity_id   → core.entities.id         (listings_entity_id_fkey)
///     stock_id    → commerce.stock_registry.id (listings_stock_id_fkey)
///
///   PostgREST embeds (`unit:unit_id(name)`, `location:location_id(name)`,
///   `stock:stock_id(...)`) resolve relationships from the PostgREST schema
///   cache. After the recent schema changes that cache is stale for these
///   cross-schema FKs, so the whole query fails with a
///   "Could not find a relationship ... in the schema cache" error.
///
///   Therefore the listings query selects SCALAR FK columns only and the
///   referenced display data is resolved with separate batched lookups:
///     unit_name     ← core.units             (fetchUnitsByIds)
///     location_name ← core.locations         (fetchLocationsByIds)
///     quantities    ← commerce.stock_registry (fetchStockByIds)
///
/// sellerName/sellerRating resolved via separate 2-hop query:
///   entity_id → core.entities → commerce.business_profiles
/// All queries are scoped via RLS — no user_id from frontend.
class MarketplaceRemoteDataSource {
  final SupabaseClient _client;

  MarketplaceRemoteDataSource({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  /// Session cache of `core.geography_levels.id → level_order`.
  ///
  /// Geography levels are static reference data, so reusing them for the
  /// lifetime of this data source is safe and removes one round trip from
  /// every location-hierarchy resolution after the first.
  final Map<String, int> _levelOrderCache = <String, int>{};

  /// PostgREST select fragment — scalar columns only, no FK embeds.
  /// (Cross-schema embeds depend on the PostgREST schema cache, which is
  /// stale for these relationships; see the class docs above.)
  static const String _listingSelectQuery = '''
    id, title, description, price_per_unit, currency, status, images,
    contact_visibility, is_promoted, promoted_until, created_at, updated_at,
    entity_id, variant_id, stock_id, unit_id, location_id, quantity_offered
  ''';

  /// Resolve unit names for the given unit IDs (id → name).
  ///
  /// Uses a direct `core.units` query keyed on the scalar `unit_id` FK column
  /// instead of a PostgREST embed, so it never depends on the schema cache.
  Future<Map<String, String>> fetchUnitsByIds(Set<String> unitIds) async {
    final ids = unitIds.where((id) => id.isNotEmpty).toList();
    if (ids.isEmpty) return const {};
    try {
      final response = await _client
          .schema('core')
          .from('units')
          .select('id, name')
          .inFilter('id', ids);
      final rows = (response as List).cast<Map<String, dynamic>>();
      return {
        for (final row in rows)
          if (row['id'] != null)
            row['id'].toString(): row['name']?.toString() ?? '',
      };
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch units: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch units: $e');
    }
  }

  /// Resolve location names for the given location IDs (id → name).
  ///
  /// Direct `core.locations` query — never depends on the schema cache.
  Future<Map<String, String>> fetchLocationsByIds(
    Set<String> locationIds,
  ) async {
    final ids = locationIds.where((id) => id.isNotEmpty).toList();
    if (ids.isEmpty) return const {};
    try {
      final response = await _client
          .schema('core')
          .from('locations')
          .select('id, name')
          .inFilter('id', ids);
      final rows = (response as List).cast<Map<String, dynamic>>();
      return {
        for (final row in rows)
          if (row['id'] != null)
            row['id'].toString(): row['name']?.toString() ?? '',
      };
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch locations: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch locations: $e');
    }
  }

  /// Search canonical `core.locations` entries by name (seller-side picker
  /// fallback when the active context has no location configured).
  ///
  /// Read-only, ordered, capped — never creates or fabricates location ids.
  Future<List<({String id, String name})>> searchLocations(String query) async {
    try {
      final base = _client.schema('core').from('locations').select('id, name');
      final trimmed = query.trim();
      final filtered = trimmed.isEmpty
          ? base
          : base.ilike('name', '%$trimmed%');
      final response = await filtered.order('name', ascending: true).limit(50);
      final rows = (response as List).cast<Map<String, dynamic>>();
      return [
        for (final row in rows)
          if (row['id'] != null)
            (id: row['id'].toString(), name: row['name']?.toString() ?? ''),
      ];
    } on PostgrestException catch (e) {
      throw Exception('Failed to search locations: ${e.message}');
    } catch (e) {
      throw Exception('Failed to search locations: $e');
    }
  }

  /// Resolve the canonical geographic hierarchy for the given location ids.
  ///
  /// Walks `core.locations.parent_id` up to the country and labels rows by
  /// `core.geography_levels.level_order`
  /// (1 country → 2 county → 3 sub-county → 4 ward).
  ///
  /// Lets the UI show a compact "Ward, County" on cards and the full
  /// country → ward path on details. Names come only from `core.locations`;
  /// nothing is inferred or fabricated.
  Future<
    Map<
      String,
      ({
        String name,
        String level1,
        String level2,
        String level3,
        String level4,
      })
    >
  >
  fetchLocationHierarchies(Set<String> locationIds) async {
    final ids = locationIds.where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return const {};

    // location id → (name, level_id, parent_id)
    final nodes = <String, ({String name, String levelId, String parentId})>{};
    var pending = <String>{...ids};

    // Geography levels are static reference data: reuse cached orders and
    // fetch only the ids not seen yet. The fetch is started as soon as the
    // first level ids are known and overlapped with the remaining parent
    // walk, so it adds no extra sequential round trip.
    Future<Map<String, int>>? levelOrdersFuture;
    final requestedLevelIds = <String>{};

    void ensureLevelOrders(Set<String> levelIds) {
      final missing = levelIds
          .where(
            (id) =>
                id.isNotEmpty &&
                !_levelOrderCache.containsKey(id) &&
                !requestedLevelIds.contains(id),
          )
          .toSet();
      if (missing.isEmpty) return;
      requestedLevelIds.addAll(missing);
      final previous = levelOrdersFuture;
      levelOrdersFuture = () async {
        final already = previous == null
            ? const <String, int>{}
            : await previous;
        final fetched = await _fetchGeographyLevelOrders(missing);
        return {...already, ...fetched};
      }();
    }

    for (var depth = 0; depth < 6 && pending.isNotEmpty; depth++) {
      final batch = pending.take(200).toList();
      pending = <String>{};
      try {
        final response =
            (await _client
                        .schema('core')
                        .from('locations')
                        .select('id, name, level_id, parent_id')
                        .inFilter('id', batch)
                    as List)
                .cast<Map<String, dynamic>>();
        for (final row in response) {
          final id = row['id']?.toString();
          if (id == null || id.isEmpty) continue;
          final node = (
            name: row['name']?.toString() ?? '',
            levelId: row['level_id']?.toString() ?? '',
            parentId: row['parent_id']?.toString() ?? '',
          );
          nodes[id] = node;
          if (node.parentId.isNotEmpty && !nodes.containsKey(node.parentId)) {
            pending.add(node.parentId);
          }
        }
      } catch (_) {
        break;
      }

      // Start (or extend) the geography-level fetch while the walk continues.
      ensureLevelOrders(nodes.values.map((n) => n.levelId).toSet());
    }

    // Sweep any level ids discovered after the overlapped fetch was started.
    ensureLevelOrders(nodes.values.map((n) => n.levelId).toSet());

    final levelOrders = <String, int>{..._levelOrderCache};
    if (levelOrdersFuture != null) {
      levelOrders.addAll(await levelOrdersFuture!);
    }
    _levelOrderCache.addAll(levelOrders);

    String nameAtLevel(String startId, int order) {
      var currentId = startId;
      var guard = 0;
      while (currentId.isNotEmpty && guard++ < 6) {
        final node = nodes[currentId];
        if (node == null) return '';
        if (levelOrders[node.levelId] == order) return node.name;
        currentId = node.parentId;
      }
      return '';
    }

    return {
      for (final id in ids)
        id: (
          name: nodes[id]?.name ?? '',
          level1: nameAtLevel(id, 1),
          level2: nameAtLevel(id, 2),
          level3: nameAtLevel(id, 3),
          level4: nameAtLevel(id, 4),
        ),
    };
  }

  /// Fetch `core.geography_levels.id → level_order` for the given level ids.
  Future<Map<String, int>> _fetchGeographyLevelOrders(
    Set<String> levelIds,
  ) async {
    if (levelIds.isEmpty) return const {};
    try {
      final response =
          (await _client
                      .schema('core')
                      .from('geography_levels')
                      .select('id, level_order')
                      .inFilter('id', levelIds.toList())
                  as List)
              .cast<Map<String, dynamic>>();
      return {
        for (final row in response)
          if (row['id'] != null && row['level_order'] != null)
            row['id'].toString(): (row['level_order'] as num).toInt(),
      };
    } catch (_) {
      return const {};
    }
  }

  /// Resolve stock quantities for the given stock IDs
  /// (id → (quantity, reserved_quantity)).
  ///
  /// Direct `commerce.stock_registry` query — never depends on the schema cache.
  Future<Map<String, ({double quantity, double reservedQuantity})>>
  fetchStockByIds(Set<String> stockIds) async {
    final ids = stockIds.where((id) => id.isNotEmpty).toList();
    if (ids.isEmpty) return const {};
    try {
      final response = await _client
          .schema('commerce')
          .from('stock_registry')
          .select('id, quantity, reserved_quantity')
          .inFilter('id', ids);
      final rows = (response as List).cast<Map<String, dynamic>>();
      return {
        for (final row in rows)
          if (row['id'] != null)
            row['id'].toString(): (
              quantity: (row['quantity'] as num?)?.toDouble() ?? 0,
              reservedQuantity:
                  (row['reserved_quantity'] as num?)?.toDouble() ?? 0,
            ),
      };
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch stock: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch stock: $e');
    }
  }

  /// Resolve variant names for the given variant IDs (id → name).
  ///
  /// Direct `core.item_variants` query — never depends on the schema cache.
  Future<Map<String, String>> fetchVariantsByIds(Set<String> variantIds) async {
    final ids = variantIds.where((id) => id.isNotEmpty).toList();
    if (ids.isEmpty) return const {};
    try {
      final response = await _client
          .schema('core')
          .from('item_variants')
          .select('id, name')
          .inFilter('id', ids);
      final rows = (response as List).cast<Map<String, dynamic>>();
      return {
        for (final row in rows)
          if (row['id'] != null)
            row['id'].toString(): row['name']?.toString() ?? '',
      };
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch variants: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch variants: $e');
    }
  }

  /// Read public product specifications from the canonical Core attribute
  /// tables. The listing only stores `variant_id`; item-level attributes are
  /// resolved through the variant's item. Internal ids and JSON blobs are not
  /// returned to the UI.
  Future<List<ListingSpecification>> fetchListingSpecifications(
    String variantId,
  ) async {
    if (variantId.isEmpty) return const [];

    Map<String, dynamic>? variantRow;
    try {
      variantRow = await _client
          .schema('core')
          .from('item_variants')
          .select('item_id')
          .eq('id', variantId)
          .maybeSingle();
    } on PostgrestException {
      variantRow = null;
    }

    final rows = <({String source, Map<String, dynamic> row})>[];
    try {
      final response = await _client
          .schema('core')
          .from('variant_attributes')
          .select(
            'attribute_id, value_text, value_number, value_boolean, '
            'value_date, enum_value_id',
          )
          .eq('variant_id', variantId);
      for (final row in (response as List).cast<Map<String, dynamic>>()) {
        rows.add((source: 'variant', row: row));
      }
    } on PostgrestException {
      // Optional presentation data; never fail the listing page.
    }

    final itemId = variantRow?['item_id']?.toString();
    if (itemId != null && itemId.isNotEmpty) {
      try {
        final response = await _client
            .schema('core')
            .from('item_attributes')
            .select(
              'attribute_id, value_text, value_number, value_boolean, '
              'value_json',
            )
            .eq('item_id', itemId);
        for (final row in (response as List).cast<Map<String, dynamic>>()) {
          rows.add((source: 'item', row: row));
        }
      } on PostgrestException {
        // Optional presentation data; never fail the listing page.
      }
    }

    if (rows.isEmpty) return const [];

    final attributeIds = <String>{};
    final enumIds = <String>{};
    for (final entry in rows) {
      final attributeId = entry.row['attribute_id']?.toString();
      if (attributeId != null && attributeId.isNotEmpty) {
        attributeIds.add(attributeId);
      }
      final enumId = entry.row['enum_value_id']?.toString();
      if (enumId != null && enumId.isNotEmpty) enumIds.add(enumId);
    }
    if (attributeIds.isEmpty) return const [];

    Map<String, Map<String, dynamic>> attributes = const {};
    try {
      final response = await _client
          .schema('core')
          .from('attribute_registry')
          .select('id, name, data_type, unit_id')
          .inFilter('id', attributeIds.toList());
      attributes = {
        for (final row in (response as List).cast<Map<String, dynamic>>())
          if (row['id'] != null) row['id'].toString(): row,
      };
    } on PostgrestException {
      return const [];
    }

    final unitIds = <String>{};
    for (final attr in attributes.values) {
      final unitId = attr['unit_id']?.toString();
      if (unitId != null && unitId.isNotEmpty) unitIds.add(unitId);
    }

    Map<String, String> units = const {};
    if (unitIds.isNotEmpty) {
      try {
        units = await fetchUnitsByIds(unitIds);
      } on Object {
        units = const {};
      }
    }

    Map<String, String> enumValues = const {};
    if (enumIds.isNotEmpty) {
      try {
        final response = await _client
            .schema('core')
            .from('attribute_enum_values')
            .select('id, value')
            .inFilter('id', enumIds.toList());
        enumValues = {
          for (final row in (response as List).cast<Map<String, dynamic>>())
            if (row['id'] != null)
              row['id'].toString(): row['value']?.toString() ?? '',
        };
      } on PostgrestException {
        enumValues = const {};
      }
    }

    final byName = <String, ListingSpecification>{};
    // Item-level values first; variant-level values take precedence when the
    // same canonical attribute is defined at both levels.
    for (final source in const ['item', 'variant']) {
      for (final entry in rows.where((r) => r.source == source)) {
        final attributeId = entry.row['attribute_id']?.toString();
        final attribute = attributeId == null ? null : attributes[attributeId];
        if (attribute == null) continue;

        final name = attribute['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;

        final rawValue =
            entry.row['value_text']?.toString().trim() ??
            entry.row['value_number']?.toString() ??
            entry.row['value_date']?.toString() ??
            (entry.row['value_boolean'] is bool
                ? ((entry.row['value_boolean'] as bool) ? 'Yes' : 'No')
                : null) ??
            (entry.row['value_json'] is String ||
                    entry.row['value_json'] is num ||
                    entry.row['value_json'] is bool
                ? entry.row['value_json'].toString()
                : null) ??
            enumValues[entry.row['enum_value_id']?.toString() ?? ''];

        if (rawValue == null || rawValue.trim().isEmpty) continue;

        var displayValue = rawValue.trim();
        final unitId = attribute['unit_id']?.toString();
        final unit = unitId == null ? null : units[unitId];
        if (unit != null && unit.isNotEmpty && !displayValue.endsWith(unit)) {
          displayValue = '$displayValue $unit';
        }

        byName[name] = ListingSpecification(name: name, value: displayValue);
      }
    }

    final result = byName.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  /// Resolve item (product) names for the given item IDs (id → name).
  ///
  /// Direct `core.items` query — never depends on the schema cache.
  Future<Map<String, String>> fetchItemsByIds(Set<String> itemIds) async {
    final ids = itemIds.where((id) => id.isNotEmpty).toList();
    if (ids.isEmpty) return const {};
    try {
      final response = await _client
          .schema('core')
          .from('items')
          .select('id, name')
          .inFilter('id', ids);
      final rows = (response as List).cast<Map<String, dynamic>>();
      return {
        for (final row in rows)
          if (row['id'] != null)
            row['id'].toString(): row['name']?.toString() ?? '',
      };
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch items: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch items: $e');
    }
  }

  /// Resolve the canonical product taxonomy for the given variant IDs.
  ///
  /// Fast path (one request): a nested PostgREST select over same-schema
  /// `core` foreign keys —
  ///   `item_variants.item_id`   → `items`
  ///   `items.category_id`       → `categories` → `domains`
  ///   `commodities.item_id`     → `commodities` (`category`)
  /// (cross-schema embeds remain avoided; these FKs are all inside `core`).
  ///
  /// If the nested select is unavailable (e.g. a stale PostgREST schema
  /// cache or a relationship changed server-side) it falls back to batched
  /// scalar lookups. Every stage stays best-effort, so a missing optional
  /// relationship never fails the listing load.
  ///
  /// Output fields are unchanged: variant name, item name, commodity
  /// category, item category and item domain.
  Future<
    Map<
      String,
      ({
        String variantName,
        String itemName,
        String commodityCategory,
        String itemCategory,
        String itemDomain,
      })
    >
  >
  fetchVariantTaxonomyByIds(Set<String> variantIds) async {
    final ids = variantIds.where((id) => id.isNotEmpty).toList();
    if (ids.isEmpty) return const {};

    final nested = await _fetchVariantTaxonomyNested(ids);
    if (nested != null) return nested;

    return _fetchVariantTaxonomyBatched(ids);
  }

  /// Single-request taxonomy resolution via same-schema PostgREST embeds.
  ///
  /// Returns null when the nested select cannot be used so the caller can
  /// fall back to batched scalar lookups (schema-cache safety).
  Future<
    Map<
      String,
      ({
        String variantName,
        String itemName,
        String commodityCategory,
        String itemCategory,
        String itemDomain,
      })
    >?
  >
  _fetchVariantTaxonomyNested(List<String> ids) async {
    List<Map<String, dynamic>> rows;
    try {
      rows =
          (await _client
                      .schema('core')
                      .from('item_variants')
                      .select(
                        'id,name,item_id,'
                        'items(name,category_id,'
                        'categories(name,domain_id,domains(name)),'
                        'commodities(category))',
                      )
                      .inFilter('id', ids)
                  as List)
              .cast<Map<String, dynamic>>();
    } catch (_) {
      return null;
    }

    Map<String, dynamic>? asMap(Object? value) {
      if (value is Map) return value.cast<String, dynamic>();
      if (value is List && value.isNotEmpty) {
        final first = value.first;
        if (first is Map) return first.cast<String, dynamic>();
      }
      return null;
    }

    final taxonomy =
        <
          String,
          ({
            String variantName,
            String itemName,
            String commodityCategory,
            String itemCategory,
            String itemDomain,
          })
        >{};
    for (final row in rows) {
      final variantId = row['id']?.toString();
      if (variantId == null || variantId.isEmpty) continue;

      final item = asMap(row['items']);
      final category = item == null ? null : asMap(item['categories']);
      final domain = category == null ? null : asMap(category['domains']);

      var commodityCategory = '';
      final commodities = item?['commodities'];
      if (commodities is List) {
        for (final commodity in commodities) {
          final value = commodity is Map
              ? commodity['category']?.toString() ?? ''
              : '';
          if (value.isNotEmpty) {
            commodityCategory = value;
            break;
          }
        }
      } else if (commodities is Map) {
        commodityCategory = commodities['category']?.toString() ?? '';
      }

      taxonomy[variantId] = (
        variantName: row['name']?.toString() ?? '',
        itemName: item?['name']?.toString() ?? '',
        commodityCategory: commodityCategory,
        itemCategory: category?['name']?.toString() ?? '',
        itemDomain: domain?['name']?.toString() ?? '',
      );
    }
    return taxonomy;
  }

  /// Batched fallback: scalar lookups, with independent stages overlapped.
  ///
  /// Request waves: variants → (items ‖ commodities) → categories → domains.
  Future<
    Map<
      String,
      ({
        String variantName,
        String itemName,
        String commodityCategory,
        String itemCategory,
        String itemDomain,
      })
    >
  >
  _fetchVariantTaxonomyBatched(List<String> ids) async {
    final variantRows =
        (await _client
                    .schema('core')
                    .from('item_variants')
                    .select('id, name, item_id')
                    .inFilter('id', ids)
                as List)
            .cast<Map<String, dynamic>>();

    final itemIds = variantRows
        .map((v) => v['item_id']?.toString())
        .where((id) => id != null && id.isNotEmpty)
        .cast<String>()
        .toSet();

    // item id → (name, category_id)
    var itemNames = <String, String>{};
    var itemCategoryIds = <String, String>{};
    // item id → commodity category (catalog taxonomy)
    var commodityCategories = <String, String>{};
    // category id → (category name, domain id)
    var categoryNames = <String, String>{};
    var categoryDomainIds = <String, String>{};
    // domain id → domain name
    var domainNames = <String, String>{};

    if (itemIds.isNotEmpty) {
      // Items and commodities are independent once item ids are known.
      await Future.wait([
        () async {
          try {
            final itemRows =
                (await _client
                            .schema('core')
                            .from('items')
                            .select('id, name, category_id')
                            .inFilter('id', itemIds.toList())
                        as List)
                    .cast<Map<String, dynamic>>();
            itemNames = {
              for (final row in itemRows)
                if (row['id'] != null)
                  row['id'].toString(): row['name']?.toString() ?? '',
            };
            itemCategoryIds = {
              for (final row in itemRows)
                if (row['id'] != null &&
                    (row['category_id']?.toString().isNotEmpty ?? false))
                  row['id'].toString(): row['category_id'].toString(),
            };
          } catch (_) {}
        }(),
        () async {
          try {
            final commodityRows =
                (await _client
                            .schema('core')
                            .from('commodities')
                            .select('item_id, category')
                            .inFilter('item_id', itemIds.toList())
                        as List)
                    .cast<Map<String, dynamic>>();
            commodityCategories = {
              for (final row in commodityRows)
                if (row['item_id'] != null)
                  row['item_id'].toString(): row['category']?.toString() ?? '',
            };
          } catch (_) {}
        }(),
      ]);

      final categoryIds = itemCategoryIds.values.toSet().toList();
      if (categoryIds.isNotEmpty) {
        try {
          final categoryRows =
              (await _client
                          .schema('core')
                          .from('categories')
                          .select('id, name, domain_id')
                          .inFilter('id', categoryIds)
                      as List)
                  .cast<Map<String, dynamic>>();
          categoryNames = {
            for (final row in categoryRows)
              if (row['id'] != null)
                row['id'].toString(): row['name']?.toString() ?? '',
          };
          categoryDomainIds = {
            for (final row in categoryRows)
              if (row['id'] != null &&
                  (row['domain_id']?.toString().isNotEmpty ?? false))
                row['id'].toString(): row['domain_id'].toString(),
          };
        } catch (_) {}

        final domainIds = categoryDomainIds.values.toSet().toList();
        if (domainIds.isNotEmpty) {
          try {
            final domainRows =
                (await _client
                            .schema('core')
                            .from('domains')
                            .select('id, name')
                            .inFilter('id', domainIds)
                        as List)
                    .cast<Map<String, dynamic>>();
            domainNames = {
              for (final row in domainRows)
                if (row['id'] != null)
                  row['id'].toString(): row['name']?.toString() ?? '',
            };
          } catch (_) {}
        }
      }
    }

    final taxonomy =
        <
          String,
          ({
            String variantName,
            String itemName,
            String commodityCategory,
            String itemCategory,
            String itemDomain,
          })
        >{};
    for (final row in variantRows) {
      final variantId = row['id']?.toString();
      if (variantId == null || variantId.isEmpty) continue;
      final itemId = row['item_id']?.toString() ?? '';
      final categoryId = itemCategoryIds[itemId] ?? '';
      final domainId = categoryDomainIds[categoryId] ?? '';
      taxonomy[variantId] = (
        variantName: row['name']?.toString() ?? '',
        itemName: itemNames[itemId] ?? '',
        commodityCategory: commodityCategories[itemId] ?? '',
        itemCategory: categoryNames[categoryId] ?? '',
        itemDomain: domainNames[domainId] ?? '',
      );
    }
    return taxonomy;
  }

  // ════════════════════════════════════════════════════════════════
  // MANAGED-STOCK PUBLISHING (PHASE 1)
  // ════════════════════════════════════════════════════════════════
  //
  // Reads `commerce.stock_registry` — the existing inventory system —
  // scoped by RLS. No cross-schema FK embeds (stale schema cache; see the
  // class docs above): scalar columns are selected and referenced display
  // data is resolved via the batched lookup helpers above.

  /// Select fragment for `commerce.stock_registry` — scalar columns only.
  static const String _stockSelectQuery = '''
    id, entity_id, variant_id, product_id, unit_id, location_id,
    quantity, reserved_quantity, status
  ''';

  /// Fetch managed stock owned by the authenticated user (RLS-scoped).
  ///
  /// Only `active` records with positive on-hand quantity are returned.
  /// Availability (`quantity - reserved_quantity > 0`) is enforced
  /// client-side by the repository enrichment layer.
  ///
  /// When [entityId] is provided the result is additionally scoped to that
  /// entity, so the active workspace's entity is respected.
  Future<List<Map<String, dynamic>>> fetchManagedStock({
    String? entityId,
  }) async {
    try {
      var query = _client
          .schema('commerce')
          .from('stock_registry')
          .select(_stockSelectQuery)
          .eq('status', 'active')
          .gt('quantity', 0);
      if (entityId != null && entityId.isNotEmpty) {
        query = query.eq('entity_id', entityId);
      }
      final response = await query.order('updated_at', ascending: false);
      return (response as List).cast<Map<String, dynamic>>();
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch managed stock: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch managed stock: $e');
    }
  }

  /// Fetch a single managed stock record by id (RLS-scoped).
  Future<Map<String, dynamic>?> fetchManagedStockById(String stockId) async {
    try {
      final response = await _client
          .schema('commerce')
          .from('stock_registry')
          .select(_stockSelectQuery)
          .eq('id', stockId)
          .maybeSingle();
      return response;
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch managed stock: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch managed stock: $e');
    }
  }

  /// Publish a listing from managed stock via the
  /// `marketplace.publish_listing_from_stock` RPC.
  ///
  /// The client only supplies the stock id, price, title, description and
  /// images. entity_id / variant_id / unit_id / location_id / quantity are
  /// resolved server-side under RLS — the client never inserts into
  /// `marketplace.listings` directly.
  ///
  /// NOTE: `PostgrestException` is deliberately NOT wrapped so callers can
  /// map error codes/messages (unique violation, insufficient stock,
  /// unauthorized, invalid price) for user-friendly handling.
  Future<Map<String, dynamic>?> publishListingFromStock({
    required String stockId,
    required double pricePerUnit,
    String? title,
    String? description,
    required List<String> images,
  }) async {
    final params = <String, dynamic>{
      'p_stock_id': stockId,
      'p_price_per_unit': pricePerUnit,
      if (title != null && title.trim().isNotEmpty) 'p_title': title.trim(),
      if (description != null && description.trim().isNotEmpty)
        'p_description': description.trim(),
      'p_images': images,
    };
    final response = await _client
        .schema('marketplace')
        .rpc('publish_listing_from_stock', params: params);
    // The RPC may return the created listing (RETURNING), a row set, or
    // nothing at all. Parse defensively.
    if (response is Map<String, dynamic>) return response;
    if (response is List && response.isNotEmpty) {
      final first = response.first;
      if (first is Map<String, dynamic>) return first;
    }
    return null;
  }

  /// Fetch all listings (with optional filters).
  Future<List<Map<String, dynamic>>> fetchListings({
    String? category,
    String? searchQuery,
    String? sellerId,
    String? statusFilter,
  }) async {
    try {
      var query = _client
          .schema('marketplace')
          .from('listings')
          .select(_listingSelectQuery);

      // Deleted listings are never returned, including explicit seller status filters.
      query = query.neq('status', 'deleted');
      if (statusFilter != null && statusFilter.isNotEmpty) {
        final statusValues = statusFilter;
        query = query.or('status.in.($statusValues)');
      } else {
        query = query.not('status', 'eq', 'archived');
      }

      if (sellerId != null) {
        query = query.eq('entity_id', sellerId);
      }

      if (searchQuery != null && searchQuery.isNotEmpty) {
        query = query.ilike('title', '%$searchQuery%');
      }

      final response = await query.order('created_at', ascending: false);
      return (response as List).cast<Map<String, dynamic>>();
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch listings: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch listings: $e');
    }
  }

  /// Fetch a bounded candidate set for the homepage Marketplace preview.
  ///
  /// Filtering is performed by PostgREST so unrelated/non-promoted listings
  /// are never transferred to the homepage. The client still selects a
  /// category-diverse subset of up to eight from these candidates.
  Future<List<Map<String, dynamic>>> fetchHomepagePromotedListings({
    int limit = 32,
  }) async {
    final boundedLimit = limit.clamp(1, 32).toInt();
    try {
      final response = await _client
          .schema('marketplace')
          .from('listings')
          .select(_listingSelectQuery)
          .eq('status', 'active')
          .eq('is_promoted', true)
          .order('created_at', ascending: false)
          .limit(boundedLimit);
      return (response as List).cast<Map<String, dynamic>>();
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch homepage promoted listings: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch homepage promoted listings: $e');
    }
  }

  /// Fetch a single listing by ID.
  Future<Map<String, dynamic>?> fetchListingById(String id) async {
    try {
      final response = await _client
          .schema('marketplace')
          .from('listings')
          .select(_listingSelectQuery)
          .eq('id', id)
          .neq('status', 'deleted')
          .maybeSingle();
      return response;
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch listing: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch listing: $e');
    }
  }

  /// Public seller presentation identity for Marketplace listings.
  ///
  /// The canonical identity tables are intentionally private. This calls the
  /// controlled, SECURITY DEFINER read contract which returns only the seller
  /// entity name, public first name and entity/individual kind for listings the
  /// caller may already read. It never returns phone, email, full profile names,
  /// auth ids or arbitrary entity/profile lookups.
  static const String publicListingSellerRpc = 'get_public_listing_sellers';
  static const int publicListingSellerMaxIds = 200;

  Future<Map<String, Map<String, dynamic>>>
  fetchPublicSellerIdentitiesByListingIds(Set<String> listingIds) async {
    final ids = listingIds.where((id) => id.isNotEmpty).toList();
    if (ids.isEmpty) return const {};

    try {
      final result = <String, Map<String, dynamic>>{};
      for (
        var start = 0;
        start < ids.length;
        start += publicListingSellerMaxIds
      ) {
        final end = start + publicListingSellerMaxIds > ids.length
            ? ids.length
            : start + publicListingSellerMaxIds;
        final response = await _client.rpc(
          publicListingSellerRpc,
          params: {'p_listing_ids': ids.sublist(start, end)},
        );
        final rows = response is List
            ? response.cast<Map<String, dynamic>>()
            : response is Map<String, dynamic>
            ? [response]
            : const <Map<String, dynamic>>[];
        for (final row in rows) {
          if (row['listing_id'] != null) {
            result[row['listing_id'].toString()] =
                publicSellerIdentityFromRpcRow(row);
          }
        }
      }
      return result;
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch public seller identity: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch public seller identity: $e');
    }
  }

  /// Map one public seller RPC row into the existing listing seller fields.
  ///
  /// Kept as a pure static helper so the contract can be tested without a live
  /// database. Unknown keys (including any accidental contact/full-name fields)
  /// are ignored.
  static Map<String, dynamic> publicSellerIdentityFromRpcRow(
    Map<String, dynamic> row,
  ) {
    final entityName = row['seller_entity_name']?.toString();
    final firstName = row['seller_public_first_name']?.toString();
    final isProfileOwned = row['seller_kind']?.toString() == 'individual';
    return {
      'seller_entity_id': row['seller_entity_id']?.toString(),
      'seller_entity_name': entityName,
      'seller_first_name': firstName,
      'seller_is_profile_owned': isProfileOwned,
      'seller_display_name': sellerIdentityDisplayName(
        entityName: entityName,
        firstName: firstName,
        isProfileOwned: isProfileOwned,
      ),
    };
  }

  /// Create a new listing.
  Future<Map<String, dynamic>> createListing(
    Map<String, dynamic> payload,
  ) async {
    try {
      final response = await _client
          .schema('marketplace')
          .from('listings')
          .insert({
            ...payload,
            'status': 'draft',
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();
      return response;
    } on PostgrestException catch (e) {
      throw Exception('Failed to create listing: ${e.message}');
    } catch (e) {
      throw Exception('Failed to create listing: $e');
    }
  }

  /// Update an existing listing through the canonical edit RPC.
  ///
  /// Legacy callers may still pass a broad payload, but only the canonical
  /// editable fields are forwarded. Protected lifecycle/ownership fields are
  /// never sent to the backend.
  Future<Map<String, dynamic>> updateListing(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final changes = <String, dynamic>{};
    for (final key in const [
      'title',
      'description',
      'price_per_unit',
      'currency',
    ]) {
      if (payload.containsKey(key)) changes[key] = payload[key];
    }
    if (changes.isEmpty) {
      throw Exception('No editable listing fields provided.');
    }
    try {
      final response = await _client
          .schema('marketplace')
          .rpc(
            'update_listing',
            params: {'p_listing_id': id, 'p_changes': changes},
          );
      final row = MarketplaceRemoteDataSource._firstListingRow(response);
      if (row == null) {
        throw Exception('Listing update returned no row.');
      }
      return row;
    } on PostgrestException catch (e) {
      throw Exception('Failed to update listing: ${e.message}');
    } catch (e) {
      throw Exception('Failed to update listing: $e');
    }
  }

  /// Permanently remove a listing from Marketplace via the canonical RPC.
  /// Historical orders, unlocks, stock and reputation records are preserved.
  Future<void> deleteListing(String id) async {
    try {
      await _client
          .schema('marketplace')
          .rpc('delete_listing', params: {'p_listing_id': id});
    } on PostgrestException catch (e) {
      throw Exception('Failed to delete listing: ${e.message}');
    } catch (e) {
      throw Exception('Failed to delete listing: $e');
    }
  }

  /// Archive (soft-delete) a listing through the canonical lifecycle RPC.
  Future<void> archiveListing(String id) async {
    try {
      await _client
          .schema('marketplace')
          .rpc(
            'set_listing_status',
            params: {'p_listing_id': id, 'p_status': 'archived'},
          );
    } on PostgrestException catch (e) {
      throw Exception('Failed to archive listing: ${e.message}');
    } catch (e) {
      throw Exception('Failed to archive listing: $e');
    }
  }

  /// Publish a listing (move to active) through the canonical lifecycle RPC.
  Future<Map<String, dynamic>> publishListing(String id) async {
    try {
      final response = await _client
          .schema('marketplace')
          .rpc(
            'set_listing_status',
            params: {'p_listing_id': id, 'p_status': 'active'},
          );
      final row = MarketplaceRemoteDataSource._firstListingRow(response);
      if (row == null) {
        throw Exception('Listing activation returned no row.');
      }
      return row;
    } on PostgrestException catch (e) {
      throw Exception('Failed to publish listing: ${e.message}');
    } catch (e) {
      throw Exception('Failed to publish listing: $e');
    }
  }

  /// Update inventory — writes to commerce.stock_registry via stock_id.
  Future<void> updateInventory({
    required String listingId,
    double? availableQuantity,
    double? reservedQuantity,
  }) async {
    try {
      // Lookup stock_id from the listing
      final listing = await _client
          .schema('marketplace')
          .from('listings')
          .select('stock_id')
          .eq('id', listingId)
          .maybeSingle();

      if (listing == null) throw Exception('Listing not found');

      final stockId = listing['stock_id'];
      if (stockId == null) {
        throw Exception('Listing has no associated stock record');
      }

      // Update commerce.stock_registry
      final stockUpdates = <String, dynamic>{};
      if (availableQuantity != null) {
        stockUpdates['quantity'] = availableQuantity;
      }
      if (reservedQuantity != null) {
        stockUpdates['reserved_quantity'] = reservedQuantity;
      }
      stockUpdates['updated_at'] = DateTime.now().toIso8601String();

      await _client
          .schema('commerce')
          .from('stock_registry')
          .update(stockUpdates)
          .eq('id', stockId);

      // Auto-mark sold_out if stock reaches zero
      if (availableQuantity != null && availableQuantity <= 0) {
        await _client
            .schema('marketplace')
            .from('listings')
            .update({
              'status': 'sold_out',
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', listingId);
      }
    } on PostgrestException catch (e) {
      throw Exception('Failed to update inventory: ${e.message}');
    } catch (e) {
      throw Exception('Failed to update inventory: $e');
    }
  }

  /// Get seller listing stats.
  Future<Map<String, dynamic>> fetchSellerStats(String entityId) async {
    try {
      final response = await _client
          .schema('marketplace')
          .from('listings')
          .select('status')
          .eq('entity_id', entityId);

      final listings = (response as List).cast<Map<String, dynamic>>();
      final active = listings.where((l) => l['status'] == 'active').length;
      final total = listings.length;

      return {
        'total_listings': total,
        'active_listings': active,
        'total_sold': 0,
      };
    } on PostgrestException catch (e) {
      throw Exception('Failed to fetch seller stats: ${e.message}');
    } catch (e) {
      throw Exception('Failed to fetch seller stats: $e');
    }
  }

  // ════════════════════════════════════════════════════════════════
  // LISTING EDIT — CANONICAL MUTATION RPCS
  // ════════════════════════════════════════════════════════════════
  //
  // Editing existing listings is limited to the two deployed canonical RPCs:
  //   update_listing   (metadata only — title/description/price/currency)
  //   set_listing_status (active | inactive)
  //
  // PostgrestException is deliberately NOT wrapped so callers can map error
  // codes/messages (unauthorized, no stock, invalid value) into friendly UI
  // messages. No auth.uid()/entity_id/ownership claim is ever sent — the
  // backend authorizes via the authenticated session and can_manage.

  static const String updateListingRpc = 'update_listing';
  static const String setListingStatusRpc = 'set_listing_status';
  static const String createListingOrderRpc = 'create_listing_order';
  static const String cancelListingOrderRpc = 'cancel_listing_order';
  static const String confirmDeliveryRpc = 'confirm_listing_order_delivery';
  static const String requestContactUnlockPaymentRpc =
      'request_contact_unlock_payment';
  static const String contactUnlockStatusRpc = 'contact_unlock_status';
  static const String sellerContactForUnlockRpc =
      'get_seller_contact_for_unlock';
  static const String contactUnlockFunctionName = 'mpesa-contact-unlock';

  /// Update listing metadata via `marketplace.update_listing(uuid, jsonb)`.
  ///
  /// The jsonb payload is produced by [editableListingChangesPayload] so only
  /// changed editable fields (title / description / price_per_unit / currency)
  /// are ever transmitted.
  Future<Map<String, dynamic>?> updateListingDetails({
    required String listingId,
    required ListingEditChanges changes,
  }) async {
    final response = await _client
        .schema('marketplace')
        .rpc(
          updateListingRpc,
          params: {
            'p_listing_id': listingId,
            'p_changes': editableListingChangesPayload(changes),
          },
        );
    return MarketplaceRemoteDataSource._firstListingRow(response);
  }

  /// Set a listing's status via `marketplace.set_listing_status(uuid, text)`.
  ///
  /// Only `active` and `inactive` are supported by the backend. Activation is
  /// stock-validated server-side (stock_registry.quantity > 0).
  Future<Map<String, dynamic>?> setListingStatus({
    required String listingId,
    required String status,
  }) async {
    final response = await _client
        .schema('marketplace')
        .rpc(
          setListingStatusRpc,
          params: {'p_listing_id': listingId, 'p_status': status},
        );
    return MarketplaceRemoteDataSource._firstListingRow(response);
  }

  /// Create an order from an active listing via the canonical commerce RPC.
  ///
  /// The client sends only listing id, quantity and a retry key. Buyer/seller
  /// entities, price, currency, stock identity and totals are derived by the
  /// backend. A duplicate retry with the same key returns the existing order.
  Future<Map<String, dynamic>?> createListingOrder({
    required String listingId,
    required double quantity,
    required String idempotencyKey,
  }) async {
    final response = await _client
        .schema('commerce')
        .rpc(
          createListingOrderRpc,
          params: {
            'p_listing_id': listingId,
            'p_quantity': quantity,
            'p_idempotency_key': idempotencyKey,
          },
        );
    return _firstRpcRow(response);
  }

  /// Cancel a pending order as the authenticated buyer. The backend resolves
  /// the buyer identity and releases the reservation exactly once.
  Future<Map<String, dynamic>?> cancelListingOrder({
    required String orderId,
    String? reason,
  }) async {
    final response = await _client
        .schema('commerce')
        .rpc(
          cancelListingOrderRpc,
          params: {'p_order_id': orderId, 'p_reason': reason},
        );
    return _firstRpcRow(response);
  }

  /// Confirm delivery of a shipped order as the authenticated buyer. The
  /// backend resolves the buyer identity and does not mutate stock/payment.
  Future<Map<String, dynamic>?> confirmListingOrderDelivery({
    required String orderId,
    String? reason,
  }) async {
    final response = await _client
        .schema('commerce')
        .rpc(
          confirmDeliveryRpc,
          params: {'p_order_id': orderId, 'p_reason': reason},
        );
    return _firstRpcRow(response);
  }

  /// Read one order for the authenticated buyer. RLS scopes the query; no
  /// buyer id is sent by the client.
  Future<Map<String, dynamic>?> fetchBuyerOrder(String orderId) async {
    final response = await _client
        .schema('commerce')
        .from('orders')
        .select(
          'id, listing_id, buyer_entity_id, seller_entity_id, quantity, '
          'total_amount, currency, status, created_at, updated_at',
        )
        .eq('id', orderId)
        .maybeSingle();
    return response;
  }

  /// Read the authenticated buyer's order history. RLS scopes rows to the
  /// current buyer profile.
  Future<List<Map<String, dynamic>>> fetchBuyerOrders() async {
    final response = await _client
        .schema('commerce')
        .from('orders')
        .select(
          'id, listing_id, buyer_entity_id, seller_entity_id, quantity, '
          'total_amount, currency, status, created_at, updated_at',
        )
        .order('created_at', ascending: false);
    return (response as List).cast<Map<String, dynamic>>();
  }

  /// Read the line rows for one authenticated buyer order. RLS scopes the
  /// parent order and its items to the current buyer profile.
  Future<List<Map<String, dynamic>>> fetchBuyerOrderItems(
    String orderId,
  ) async {
    final response = await _client
        .schema('commerce')
        .from('order_items')
        .select(
          'id, order_id, listing_id, product_id, variant_id, unit_id, unit, '
          'quantity, price_per_unit, total_amount, created_at',
        )
        .eq('order_id', orderId)
        .order('created_at', ascending: true);
    return (response as List).cast<Map<String, dynamic>>();
  }

  /// Create or reuse the contact-unlock Finance obligation and M-Pesa
  /// payment attempt for the authenticated buyer.
  Future<Map<String, dynamic>?> requestContactUnlockPayment({
    required String listingId,
    required String phone,
    required String idempotencyKey,
  }) async {
    final response = await _client
        .schema('marketplace')
        .rpc(
          requestContactUnlockPaymentRpc,
          params: {
            'p_listing_id': listingId,
            'p_phone': phone,
            'p_idempotency_key': idempotencyKey,
          },
        );
    return _firstRpcRow(response);
  }

  /// Invoke the provider-independent Edge Function after Finance has created
  /// the payment attempt. The function never receives a service-role key.
  Future<void> initiateContactUnlockMpesa({
    required String paymentAttemptId,
    required String obligationId,
    required String phone,
    required double amount,
    required String currency,
  }) async {
    try {
      final response = await _client.functions.invoke(
        contactUnlockFunctionName,
        body: {
          'action': 'initiate',
          'paymentAttemptId': paymentAttemptId,
          'obligationId': obligationId,
          'phone': phone,
          'amount': amount,
          'currency': currency,
        },
      );
      final data = response.data;
      if (data is! Map || data['ok'] != true) {
        throw Exception('Contact-unlock provider request failed.');
      }
    } on FunctionException catch (error) {
      if (error.status == 503 && isProviderUnconfigured(error)) {
        throw const ContactUnlockProviderUnavailable();
      }
      throw Exception('Contact-unlock provider request failed.');
    }
  }

  static bool isProviderUnconfigured(FunctionException error) {
    final details = error.details;
    if (details is Map && details['error'] == 'mpesa_provider_not_configured') {
      return true;
    }
    return details?.toString().contains('mpesa_provider_not_configured') ==
        true;
  }

  /// Read the authenticated buyer's current unlock/payment state.
  Future<Map<String, dynamic>?> fetchContactUnlockStatus(
    String listingId,
  ) async {
    final response = await _client
        .schema('marketplace')
        .rpc(contactUnlockStatusRpc, params: {'p_listing_id': listingId});
    return _firstRpcRow(response);
  }

  /// Reveal seller contact details. The backend enforces completed payment and
  /// an active, unexpired unlock for the authenticated buyer.
  Future<Map<String, dynamic>?> fetchSellerContactForUnlock(
    String listingId,
  ) async {
    final response = await _client
        .schema('marketplace')
        .rpc(sellerContactForUnlockRpc, params: {'p_listing_id': listingId});
    return _firstRpcRow(response);
  }

  static Map<String, dynamic>? _firstRpcRow(dynamic response) {
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    if (response is List) {
      for (final item in response) {
        if (item is Map<String, dynamic>) return item;
        if (item is Map) return Map<String, dynamic>.from(item);
      }
    }
    return null;
  }

  /// Defensively extracts a single listing row from an RPC response that may
  /// be a bare row map, a `{ data: [...] }` envelope, an empty list, or null.
  static Map<String, dynamic>? _firstListingRow(dynamic response) {
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    if (response is List) {
      for (final item in response) {
        if (item is Map<String, dynamic>) return item;
        if (item is Map) return Map<String, dynamic>.from(item);
      }
    }
    return null;
  }

  // ════════════════════════════════════════════════════════════════
  // LISTING MEDIA (HARDENED EDGE-FUNCTION CONTRACT)
  // ════════════════════════════════════════════════════════════════
  //
  // Listing images live in the PRIVATE media bucket and are reached only
  // through the deployed edge functions:
  //   upload_media        (multipart; context="listings", context_id)
  //   media_get_by_context(returns signed URLs)
  //   delete_media        (file_id)
  //
  // The client never touches Storage directly, never sends user_id/entity_id
  // as an authorization mechanism, and never builds storage paths.
  //
  // Context contract:
  //   context    = "listings"
  //   context_id = marketplace.listings.id

  static const String _listingMediaContextType = 'listings';
  static const String _uploadMediaFunction = 'upload_media';
  static const String _mediaGetByContextFunction = 'media_get_by_context';
  static const String _deleteMediaFunction = 'delete_media';

  /// Upload a single WebP listing image to the authenticated user's listing.
  ///
  /// The authenticated backend derives the user and attaches the uploaded
  /// media to the listing's images through the trusted flow — the client
  /// never writes `listing.images`.
  Future<void> uploadListingMedia({
    required Uint8List bytes,
    required String fileName,
    required String listingId,
  }) async {
    try {
      final response = await _client.functions.invoke(
        _uploadMediaFunction,
        body: {'context': _listingMediaContextType, 'context_id': listingId},
        files: [
          http.MultipartFile.fromBytes(
            'file',
            bytes,
            filename: fileName,
            contentType: MediaType('image', 'webp'),
          ),
        ],
      );
      final reason = MarketplaceRemoteDataSource.uploadFailureReason(
        response.data,
      );
      if (reason != null) {
        throw Exception(_describeMediaError('Photo upload failed', reason));
      }
    } on FunctionException catch (e) {
      throw Exception(_describeMediaFunctionError('Photo upload failed', e));
    }
  }

  /// Retrieve signed URLs for a listing's media via `media_get_by_context`.
  Future<List<String>> fetchListingMediaUrls(String listingId) async {
    final entries = await fetchListingMediaEntries(listingId);
    return [
      for (final entry in entries)
        if (entry['url'] != null) entry['url']!,
    ];
  }

  /// Retrieve a listing's media entries (id + signed URL) via
  /// `media_get_by_context`.
  Future<List<Map<String, String>>> fetchListingMediaEntries(
    String listingId,
  ) async {
    try {
      final response = await _client.functions.invoke(
        _mediaGetByContextFunction,
        body: {'context': _listingMediaContextType, 'context_id': listingId},
      );
      return MarketplaceRemoteDataSource.mediaFileEntries(response.data);
    } on FunctionException catch (e) {
      // ignore: avoid_print
      print(
        '[media_get_by_context] status=${e.status} '
        'details=${e.details} reason=${e.reasonPhrase}',
      );
      // Diagnostic: surface the function's error body (see TODO to restore
      // treating a genuine "no media" 404 as an empty album once the body
      // wording is known).
      throw Exception(
        _describeMediaFunctionError('Failed to load listing photos', e),
      );
    }
  }

  /// Delete a listing image by `media.files.id` via `delete_media`.
  ///
  /// The backend handles ownership, detach, soft delete and Storage cleanup.
  Future<void> deleteListingMedia(String fileId) async {
    try {
      final response = await _client.functions.invoke(
        _deleteMediaFunction,
        body: {'file_id': fileId},
      );
      final reason = MarketplaceRemoteDataSource.deleteFailureReason(
        response.data,
      );
      if (reason != null) {
        throw Exception(_describeMediaError('Photo removal failed', reason));
      }
    } on FunctionException catch (e) {
      throw Exception(_describeMediaFunctionError('Photo removal failed', e));
    }
  }

  /// Returns a non-null reason when an `upload_media` payload did not confirm
  /// success.
  static String? uploadFailureReason(dynamic payload) {
    if (payload is Map) {
      if (payload['success'] == true) return null;
      return payload['error']?.toString() ??
          payload['message']?.toString() ??
          'The server rejected the photo.';
    }
    if (payload == null) return 'No response from the server.';
    return 'Unexpected response from the server.';
  }

  /// Returns a non-null reason when a `delete_media` payload did not confirm
  /// success.
  static String? deleteFailureReason(dynamic payload) {
    if (payload is Map) {
      if (payload['success'] == true) return null;
      return payload['error']?.toString() ??
          payload['message']?.toString() ??
          'The photo could not be removed.';
    }
    if (payload == null) return 'No response from the server.';
    return 'Unexpected response from the server.';
  }

  /// Normalizes a `media_get_by_context` payload into ordered media entries.
  ///
  /// Accepts both a bare list and a `{data|media|files: [...]}` envelope.
  /// Each entry exposes an `id` (media.files.id) and an http(s) `url`
  /// (temporary signed URL). Non-http references are dropped — the signed URL
  /// is the only displayable form.
  static List<Map<String, String>> mediaFileEntries(dynamic payload) {
    final List<dynamic> raw;
    if (payload is List) {
      raw = payload;
    } else if (payload is Map) {
      final inner = payload['data'] ?? payload['media'] ?? payload['files'];
      raw = inner is List ? inner : const [];
    } else {
      raw = const [];
    }

    final entries = <Map<String, String>>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final url = (item['url'] ?? item['signed_url'] ?? item['public_url'])
          ?.toString();
      final lower = url?.toLowerCase() ?? '';
      if (lower.isEmpty ||
          (!lower.startsWith('http://') && !lower.startsWith('https://'))) {
        continue;
      }
      final id = (item['id'] ?? item['file_id'] ?? item['media_id'])
          ?.toString();
      entries.add({'url': url!, if (id != null && id.isNotEmpty) 'id': id});
    }
    return entries;
  }

  static String _describeMediaError(String action, String reason) {
    return '$action: $reason';
  }

  static String _describeMediaFunctionError(
    String action,
    FunctionException e,
  ) {
    if (e.status == 401) {
      return '$action: your session has expired. Sign in and try again.';
    }
    if (e.status == 403) {
      return '$action: you do not have permission to do this.';
    }
    final details = e.details?.toString();
    if (details != null && details.isNotEmpty) {
      return '$action: $details';
    }
    return '$action: please try again.';
  }
}
