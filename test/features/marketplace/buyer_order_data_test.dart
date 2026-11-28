import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:famhub_app/features/marketplace/application/providers/marketplace_provider.dart';
import 'package:famhub_app/features/marketplace/domain/models/buyer_order_item.dart';
import 'package:famhub_app/features/marketplace/domain/models/marketplace_order.dart';
import 'package:famhub_app/features/marketplace/domain/repositories/marketplace_repository.dart';
import 'package:famhub_app/features/marketplace/infrastructure/data_sources/marketplace_remote_data_source.dart';
import 'package:famhub_app/features/marketplace/infrastructure/repositories/marketplace_repository_impl.dart';

Map<String, dynamic> _orderJson({
  String status = 'delivered',
  String? updatedAt = '2026-11-24T09:30:00Z',
}) {
  return {
    'id': 'order-1',
    'listing_id': 'listing-1',
    'buyer_entity_id': 'buyer-entity-1',
    'seller_entity_id': 'seller-entity-1',
    'quantity': 2.5,
    'total_amount': 125.50,
    'currency': 'KES',
    'status': status,
    'created_at': '2026-11-24T09:00:00Z',
    'updated_at': updatedAt,
  };
}

Map<String, dynamic> _itemJson({
  String? listingId = 'listing-1',
  String? productId = 'product-1',
  String? variantId = 'variant-1',
  String? unitId = 'unit-1',
  String? unit = 'kg',
  num? pricePerUnit = 50,
  num? totalAmount = 125.5,
}) {
  return {
    'id': 'item-1',
    'order_id': 'order-1',
    'listing_id': listingId,
    'product_id': productId,
    'variant_id': variantId,
    'unit_id': unitId,
    'unit': unit,
    'quantity': 2.5,
    'price_per_unit': pricePerUnit,
    'total_amount': totalAmount,
    'created_at': '2026-11-24T09:00:00Z',
  };
}

class _FakeMarketplaceRepository implements MarketplaceRepository {
  final List<String> orderItemReads = [];
  List<MarketplaceOrder> orders = const [];
  Map<String, List<BuyerOrderItem>> itemsByOrder = const {};

  @override
  Future<List<MarketplaceOrder>> fetchBuyerOrders() async => orders;

  @override
  Future<List<BuyerOrderItem>> fetchBuyerOrderItems(String orderId) async {
    orderItemReads.add(orderId);
    return itemsByOrder[orderId] ?? const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMarketplaceRemoteDataSource extends MarketplaceRemoteDataSource {
  _FakeMarketplaceRemoteDataSource({required this.orders, required this.items})
    : super(client: SupabaseClient('https://example.invalid', 'test-key'));

  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> items;
  final List<String> itemReads = [];

  @override
  Future<List<Map<String, dynamic>>> fetchBuyerOrders() async => orders;

  @override
  Future<List<Map<String, dynamic>>> fetchBuyerOrderItems(
    String orderId,
  ) async {
    itemReads.add(orderId);
    return items;
  }
}

void main() {
  group('MarketplaceOrder buyer parsing', () {
    test('preserves status, quantity, total, currency and updated time', () {
      final order = MarketplaceOrder.fromJson(_orderJson(status: 'accepted'));

      expect(order.id, 'order-1');
      expect(order.sellerEntityId, 'seller-entity-1');
      expect(order.status, MarketplaceOrderStatus.accepted);
      expect(order.quantity, 2.5);
      expect(order.totalAmount, 125.50);
      expect(order.currency, 'KES');
      expect(order.createdAt, DateTime.parse('2026-11-24T09:00:00Z'));
      expect(order.updatedAt, DateTime.parse('2026-11-24T09:30:00Z'));
    });

    test('maps delivered to fulfilled and tolerates missing updated_at', () {
      final json = _orderJson()..remove('updated_at');
      final order = MarketplaceOrder.fromJson(json);

      expect(order.status, MarketplaceOrderStatus.fulfilled);
      expect(order.updatedAt, isNull);
    });
  });

  group('BuyerOrderItem parsing', () {
    test('preserves order, listing, product, variant and monetary fields', () {
      final item = BuyerOrderItem.fromJson(_itemJson());

      expect(item.id, 'item-1');
      expect(item.orderId, 'order-1');
      expect(item.listingId, 'listing-1');
      expect(item.productId, 'product-1');
      expect(item.variantId, 'variant-1');
      expect(item.unitId, 'unit-1');
      expect(item.unitText, 'kg');
      expect(item.quantity, 2.5);
      expect(item.pricePerUnit, 50);
      expect(item.totalAmount, 125.5);
      expect(item.createdAt, DateTime.parse('2026-11-24T09:00:00Z'));
    });

    test('preserves nullable product/listing/variant and monetary fields', () {
      final item = BuyerOrderItem.fromJson(
        _itemJson(
          listingId: null,
          productId: null,
          variantId: null,
          unitId: null,
          unit: null,
          pricePerUnit: null,
          totalAmount: null,
        ),
      );

      expect(item.listingId, isNull);
      expect(item.productId, isNull);
      expect(item.variantId, isNull);
      expect(item.unitId, isNull);
      expect(item.unitText, isNull);
      expect(item.pricePerUnit, isNull);
      expect(item.totalAmount, isNull);
    });
  });

  group('Buyer order repository forwarding', () {
    test('maps buyer orders and forwards the item order ID', () async {
      final dataSource = _FakeMarketplaceRemoteDataSource(
        orders: [_orderJson()],
        items: [_itemJson()],
      );
      final repository = MarketplaceRepositoryImpl(dataSource);

      final orders = await repository.fetchBuyerOrders();
      final items = await repository.fetchBuyerOrderItems('order-1');

      expect(orders, hasLength(1));
      expect(orders.single.id, 'order-1');
      expect(items, hasLength(1));
      expect(items.single.id, 'item-1');
      expect(dataSource.itemReads, ['order-1']);
    });
  });

  group('Buyer order providers', () {
    test('buyerOrdersProvider reads the repository', () async {
      final repository = _FakeMarketplaceRepository()
        ..orders = [MarketplaceOrder.fromJson(_orderJson())];
      final container = ProviderContainer(
        overrides: [
          marketplaceRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final orders = await container.read(buyerOrdersProvider.future);

      expect(orders, hasLength(1));
      expect(orders.single.id, 'order-1');
    });

    test('buyerOrderItemsProvider forwards the order ID', () async {
      final repository = _FakeMarketplaceRepository()
        ..itemsByOrder = {
          'order-1': [BuyerOrderItem.fromJson(_itemJson())],
        };
      final container = ProviderContainer(
        overrides: [
          marketplaceRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final items = await container.read(
        buyerOrderItemsProvider('order-1').future,
      );

      expect(items, hasLength(1));
      expect(repository.orderItemReads, ['order-1']);
    });
  });
}
