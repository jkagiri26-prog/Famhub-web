import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:famhub_app/core/session/session_provider.dart';
import 'package:famhub_app/features/marketplace/application/providers/marketplace_provider.dart';
import 'package:famhub_app/features/marketplace/domain/models/buyer_order_item.dart';
import 'package:famhub_app/features/marketplace/domain/models/marketplace_order.dart';
import 'package:famhub_app/features/marketplace/domain/repositories/marketplace_repository.dart';
import 'package:famhub_app/features/marketplace/presentation/pages/buyer_order_detail_page.dart';
import 'package:famhub_app/features/marketplace/presentation/pages/buyer_orders_page.dart';
import 'package:famhub_app/features/reputation/application/providers/reputation_reviews_providers.dart';
import 'package:famhub_app/features/reputation/domain/models/my_reputation_state.dart';
import 'package:famhub_app/features/reputation/domain/models/order_review_opportunity.dart';
import 'package:famhub_app/features/reputation/domain/models/reputation_rating_summary.dart';
import 'package:famhub_app/features/reputation/domain/models/reputation_review.dart';
import 'package:famhub_app/features/reputation/infrastructure/reputation_reviews_service.dart';
import 'package:famhub_app/features/reputation/presentation/widgets/reputation_subject_ratings.dart';

MarketplaceOrder _order() {
  return MarketplaceOrder.fromJson({
    'id': 'order-1',
    'listing_id': 'listing-1',
    'buyer_entity_id': 'buyer-entity-1',
    'seller_entity_id': 'seller-entity-1',
    'quantity': 2.5,
    'total_amount': 125.5,
    'currency': 'KES',
    'status': 'delivered',
    'created_at': '2026-11-24T09:00:00Z',
    'updated_at': '2026-11-24T09:30:00Z',
  });
}

BuyerOrderItem _item() {
  return BuyerOrderItem.fromJson({
    'id': 'item-1',
    'order_id': 'order-1',
    'listing_id': 'listing-1',
    'product_id': 'product-1',
    'variant_id': 'variant-1',
    'unit_id': 'unit-1',
    'unit': 'kg',
    'quantity': 2.5,
    'price_per_unit': 50,
    'total_amount': 125.5,
    'created_at': '2026-11-24T09:00:00Z',
  });
}

OrderReviewOpportunity _opportunity({
  required String kind,
  String? verifiedRatingId,
}) {
  return OrderReviewOpportunity(
    orderId: 'order-1',
    orderItemId: kind == 'product' ? 'item-1' : null,
    opportunityKind: kind,
    engagementId: 'engagement-$kind',
    subjectId: 'subject-$kind',
    sellerSubjectId: 'seller-subject',
    sellerEntityId: 'seller-entity-1',
    listingId: kind == 'product' ? 'listing-1' : null,
    productId: kind == 'product' ? 'product-1' : null,
    variantId: kind == 'product' ? 'variant-1' : null,
    orderItemIds: kind == 'product' ? const ['item-1'] : const [],
    unverifiedRatingId: null,
    unverifiedRating: null,
    unverifiedRatingVerificationStatus: null,
    verifiedRatingId: verifiedRatingId,
    verifiedRating: verifiedRatingId == null ? null : 5,
    verifiedRatingVerificationStatus: verifiedRatingId == null
        ? null
        : 'verified',
    unverifiedReviewId: null,
    unverifiedReviewVerificationStatus: null,
    verifiedReviewId: null,
    verifiedReviewVerificationStatus: null,
  );
}

class _FakeMarketplaceRepository implements MarketplaceRepository {
  _FakeMarketplaceRepository({
    required this.orders,
    this.order,
    this.items = const [],
    this.holdOrders,
  });

  final List<MarketplaceOrder> orders;
  final MarketplaceOrder? order;
  final List<BuyerOrderItem> items;
  final Completer<void>? holdOrders;

  @override
  Future<List<MarketplaceOrder>> fetchBuyerOrders() async {
    if (holdOrders != null) await holdOrders!.future;
    return orders;
  }

  @override
  Future<MarketplaceOrder?> fetchBuyerOrder(String orderId) async => order;

  @override
  Future<List<BuyerOrderItem>> fetchBuyerOrderItems(String orderId) async {
    return items;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeReputationReviewsService extends ReputationReviewsService {
  _FakeReputationReviewsService({this.opportunities = const []})
    : super(
        client: SupabaseClient(
          'https://example.invalid',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final List<OrderReviewOpportunity> opportunities;
  final List<({String subjectId, int rating, String? engagementId})>
  submittedRatings = [];

  @override
  bool get isSignedIn => true;

  @override
  Future<List<OrderReviewOpportunity>> fetchOrderReviewOpportunities({
    required String orderId,
    String? orderItemId,
  }) async {
    return opportunities;
  }

  @override
  Future<String?> resolveSellerSubject(String entityId) async {
    return 'seller-subject';
  }

  @override
  Future<ReputationRatingSummary?> fetchSummary(String subjectId) async {
    return null;
  }

  @override
  Future<List<ReputationReview>> fetchReviews(
    String subjectId, {
    DateTime? cursorCreatedAt,
    String? cursorId,
    int limit = 20,
  }) async {
    return const [];
  }

  @override
  Future<MyReputationState?> fetchMyState(String subjectId) async {
    return null;
  }

  @override
  Future<void> submitRating({
    required String subjectId,
    required int rating,
    String? engagementId,
  }) async {
    submittedRatings.add((
      subjectId: subjectId,
      rating: rating,
      engagementId: engagementId,
    ));
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  required _FakeMarketplaceRepository repository,
  _FakeReputationReviewsService? service,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        isAuthenticatedProvider.overrideWithValue(true),
        marketplaceRepositoryProvider.overrideWithValue(repository),
        if (service != null)
          reputationReviewsServiceProvider.overrideWithValue(service),
      ],
      child: MaterialApp(home: page),
    ),
  );
}

void main() {
  testWidgets('buyer orders page shows loading and empty states', (
    tester,
  ) async {
    final hold = Completer<void>();
    final repository = _FakeMarketplaceRepository(
      orders: const [],
      holdOrders: hold,
    );
    await _pump(tester, const BuyerOrdersPage(), repository: repository);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('No orders yet'), findsOneWidget);
    expect(find.byType(RefreshIndicator), findsOneWidget);
  });

  testWidgets('buyer orders page renders the order list', (tester) async {
    final repository = _FakeMarketplaceRepository(orders: [_order()]);
    await _pump(tester, const BuyerOrdersPage(), repository: repository);
    await tester.pumpAndSettle();

    expect(find.text('Order order-1'), findsOneWidget);
    expect(find.text('Fulfilled'), findsOneWidget);
    expect(find.textContaining('KES 125.50'), findsOneWidget);
  });

  testWidgets('buyer order detail renders order and item information', (
    tester,
  ) async {
    final repository = _FakeMarketplaceRepository(
      orders: [_order()],
      order: _order(),
      items: [_item()],
    );
    final service = _FakeReputationReviewsService();

    await _pump(
      tester,
      const BuyerOrderDetailPage(orderId: 'order-1'),
      repository: repository,
      service: service,
    );
    await tester.pumpAndSettle();

    expect(find.text('Order details'), findsOneWidget);
    expect(find.text('Fulfilled'), findsOneWidget);
    expect(find.text('2.50 kg'), findsOneWidget);
    expect(find.text('KES 50.00'), findsOneWidget);
    expect(find.text('KES 125.50'), findsNWidgets(2));
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();
    expect(
      find.text('No review opportunity is available for this order.'),
      findsOneWidget,
    );
  });

  testWidgets('detail separates seller and product opportunities', (
    tester,
  ) async {
    final repository = _FakeMarketplaceRepository(
      orders: [_order()],
      order: _order(),
      items: [_item()],
    );
    final service = _FakeReputationReviewsService(
      opportunities: [
        _opportunity(kind: 'seller'),
        _opportunity(kind: 'product'),
      ],
    );

    await _pump(
      tester,
      const BuyerOrderDetailPage(orderId: 'order-1'),
      repository: repository,
      service: service,
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();

    expect(find.text('Seller'), findsOneWidget);
    expect(find.text('Products'), findsOneWidget);
    expect(find.text('Seller review'), findsOneWidget);
    expect(find.text('Product review'), findsOneWidget);
    expect(find.text('Rate purchase'), findsNWidgets(2));
    expect(find.text('Write verified review'), findsNWidgets(2));
  });

  testWidgets('verified rating uses the edit path', (tester) async {
    final repository = _FakeMarketplaceRepository(
      orders: [_order()],
      order: _order(),
      items: [_item()],
    );
    final service = _FakeReputationReviewsService(
      opportunities: [
        _opportunity(kind: 'product', verifiedRatingId: 'verified-rating'),
      ],
    );

    await _pump(
      tester,
      const BuyerOrderDetailPage(orderId: 'order-1'),
      repository: repository,
      service: service,
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();

    expect(find.text('Edit verified rating'), findsOneWidget);
  });

  testWidgets('generic seller reputation remains an unverified flow', (
    tester,
  ) async {
    final repository = _FakeMarketplaceRepository(orders: const []);
    final service = _FakeReputationReviewsService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reputationReviewsServiceProvider.overrideWithValue(service),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: ReputationSubjectRatings(
              kind: ReputationSubjectKind.seller,
              canonicalId: 'seller-entity-1',
              title: 'Seller ratings',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.orders, isEmpty);
    await tester.tap(find.text('Rate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save rating'));
    await tester.pumpAndSettle();

    expect(service.submittedRatings, hasLength(1));
    expect(service.submittedRatings.single.engagementId, isNull);
  });
}
