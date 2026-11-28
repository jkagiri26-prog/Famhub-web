import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:famhub_app/features/reputation/application/providers/reputation_reviews_providers.dart';
import 'package:famhub_app/features/reputation/domain/models/order_review_opportunity.dart';
import 'package:famhub_app/features/reputation/infrastructure/reputation_reviews_service.dart';

Map<String, dynamic> _opportunityJson({
  String orderId = 'order-1',
  String? orderItemId = 'item-1',
  String opportunityKind = 'product',
  String engagementId = 'engagement-1',
  String subjectId = 'subject-1',
  String sellerSubjectId = 'seller-subject-1',
  String sellerEntityId = 'seller-entity-1',
  String? listingId = 'listing-1',
  String? productId = 'product-1',
  String? variantId = 'variant-1',
  List<String>? orderItemIds = const ['item-1', 'item-2'],
  String? unverifiedRatingId,
  int? unverifiedRating,
  String? unverifiedRatingVerificationStatus,
  String? verifiedRatingId,
  int? verifiedRating,
  String? verifiedRatingVerificationStatus,
  String? unverifiedReviewId,
  String? unverifiedReviewVerificationStatus,
  String? verifiedReviewId,
  String? verifiedReviewVerificationStatus,
}) {
  return {
    'order_id': orderId,
    'order_item_id': orderItemId,
    'opportunity_kind': opportunityKind,
    'engagement_id': engagementId,
    'subject_id': subjectId,
    'seller_subject_id': sellerSubjectId,
    'seller_entity_id': sellerEntityId,
    'listing_id': listingId,
    'product_id': productId,
    'variant_id': variantId,
    'order_item_ids': orderItemIds,
    'unverified_rating_id': unverifiedRatingId,
    'unverified_rating': unverifiedRating,
    'unverified_rating_verification_status': unverifiedRatingVerificationStatus,
    'verified_rating_id': verifiedRatingId,
    'verified_rating': verifiedRating,
    'verified_rating_verification_status': verifiedRatingVerificationStatus,
    'unverified_review_id': unverifiedReviewId,
    'unverified_review_verification_status': unverifiedReviewVerificationStatus,
    'verified_review_id': verifiedReviewId,
    'verified_review_verification_status': verifiedReviewVerificationStatus,
  };
}

class _FakeReputationReviewsService extends ReputationReviewsService {
  _FakeReputationReviewsService()
    : super(client: SupabaseClient('https://example.invalid', 'test-key'));

  final List<({String orderId, String? orderItemId})> requests = [];

  @override
  Future<List<OrderReviewOpportunity>> fetchOrderReviewOpportunities({
    required String orderId,
    String? orderItemId,
  }) async {
    requests.add((orderId: orderId, orderItemId: orderItemId));
    return [
      OrderReviewOpportunity.fromJson(
        _opportunityJson(orderId: orderId, orderItemId: orderItemId),
      ),
    ];
  }
}

void main() {
  group('OrderReviewOpportunity.fromJson', () {
    test('parses no rating or review state', () {
      final opportunity = OrderReviewOpportunity.fromJson(_opportunityJson());

      expect(opportunity.unverifiedRatingId, isNull);
      expect(opportunity.verifiedRatingId, isNull);
      expect(opportunity.unverifiedReviewId, isNull);
      expect(opportunity.verifiedReviewId, isNull);
    });

    test('parses unverified-only rating and review state', () {
      final opportunity = OrderReviewOpportunity.fromJson(
        _opportunityJson(
          unverifiedRatingId: 'rating-unverified',
          unverifiedRating: 3,
          unverifiedRatingVerificationStatus: 'unverified',
          unverifiedReviewId: 'review-unverified',
          unverifiedReviewVerificationStatus: 'unverified',
        ),
      );

      expect(opportunity.unverifiedRatingId, 'rating-unverified');
      expect(opportunity.unverifiedRating, 3);
      expect(opportunity.unverifiedRatingVerificationStatus, 'unverified');
      expect(opportunity.verifiedRatingId, isNull);
      expect(opportunity.unverifiedReviewId, 'review-unverified');
      expect(opportunity.verifiedReviewId, isNull);
    });

    test('parses verified-only rating and review state', () {
      final opportunity = OrderReviewOpportunity.fromJson(
        _opportunityJson(
          verifiedRatingId: 'rating-verified',
          verifiedRating: 5,
          verifiedRatingVerificationStatus: 'verified',
          verifiedReviewId: 'review-verified',
          verifiedReviewVerificationStatus: 'verified',
        ),
      );

      expect(opportunity.verifiedRatingId, 'rating-verified');
      expect(opportunity.verifiedRating, 5);
      expect(opportunity.verifiedRatingVerificationStatus, 'verified');
      expect(opportunity.unverifiedRatingId, isNull);
      expect(opportunity.verifiedReviewId, 'review-verified');
      expect(opportunity.unverifiedReviewId, isNull);
    });

    test('keeps unverified and verified ratings distinct', () {
      final opportunity = OrderReviewOpportunity.fromJson(
        _opportunityJson(
          unverifiedRatingId: 'rating-unverified',
          unverifiedRating: 2,
          unverifiedRatingVerificationStatus: 'unverified',
          verifiedRatingId: 'rating-verified',
          verifiedRating: 5,
          verifiedRatingVerificationStatus: 'verified',
        ),
      );

      expect(
        opportunity.unverifiedRatingId,
        isNot(opportunity.verifiedRatingId),
      );
      expect(opportunity.unverifiedRating, 2);
      expect(opportunity.verifiedRating, 5);
      expect(opportunity.unverifiedRatingVerificationStatus, 'unverified');
      expect(opportunity.verifiedRatingVerificationStatus, 'verified');
    });

    test('keeps unverified and verified reviews distinct', () {
      final opportunity = OrderReviewOpportunity.fromJson(
        _opportunityJson(
          unverifiedReviewId: 'review-unverified',
          unverifiedReviewVerificationStatus: 'unverified',
          verifiedReviewId: 'review-verified',
          verifiedReviewVerificationStatus: 'verified',
        ),
      );

      expect(opportunity.unverifiedReviewId, 'review-unverified');
      expect(opportunity.verifiedReviewId, 'review-verified');
      expect(opportunity.unverifiedReviewVerificationStatus, 'unverified');
      expect(opportunity.verifiedReviewVerificationStatus, 'verified');
    });

    test('parses seller opportunity identity', () {
      final opportunity = OrderReviewOpportunity.fromJson(
        _opportunityJson(
          orderItemId: null,
          opportunityKind: 'seller',
          listingId: null,
          productId: null,
          variantId: null,
          orderItemIds: null,
        ),
      );

      expect(opportunity.isSellerOpportunity, isTrue);
      expect(opportunity.isProductOpportunity, isFalse);
      expect(opportunity.sellerSubjectId, 'seller-subject-1');
      expect(opportunity.sellerEntityId, 'seller-entity-1');
      expect(opportunity.orderItemIds, isEmpty);
    });

    test('parses product opportunity identity and order-item IDs', () {
      final opportunity = OrderReviewOpportunity.fromJson(
        _opportunityJson(orderItemIds: const ['item-1', 'item-4']),
      );

      expect(opportunity.isProductOpportunity, isTrue);
      expect(opportunity.listingId, 'listing-1');
      expect(opportunity.productId, 'product-1');
      expect(opportunity.variantId, 'variant-1');
      expect(opportunity.orderItemIds, const ['item-1', 'item-4']);
    });

    test('preserves backend-issued engagement ID', () {
      final opportunity = OrderReviewOpportunity.fromJson(
        _opportunityJson(engagementId: 'backend-engagement-id'),
      );

      expect(opportunity.engagementId, 'backend-engagement-id');
    });

    test('fails safely when nullable fields are absent', () {
      final json = _opportunityJson();
      json
        ..remove('order_item_id')
        ..remove('listing_id')
        ..remove('product_id')
        ..remove('variant_id')
        ..remove('order_item_ids')
        ..remove('unverified_rating_id')
        ..remove('verified_review_id');

      final opportunity = OrderReviewOpportunity.fromJson(json);

      expect(opportunity.orderItemId, isNull);
      expect(opportunity.listingId, isNull);
      expect(opportunity.productId, isNull);
      expect(opportunity.variantId, isNull);
      expect(opportunity.orderItemIds, isEmpty);
      expect(opportunity.unverifiedRatingId, isNull);
      expect(opportunity.verifiedReviewId, isNull);
    });
  });

  group('orderReviewOpportunitiesProvider', () {
    test('forwards orderId and orderItemId to the service', () async {
      final service = _FakeReputationReviewsService();
      final container = ProviderContainer(
        overrides: [
          reputationReviewsServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      const request = OrderReviewOpportunityRequest(
        orderId: 'order-1',
        orderItemId: 'item-1',
      );

      final opportunities = await container.read(
        orderReviewOpportunitiesProvider(request).future,
      );

      expect(service.requests, [(orderId: 'order-1', orderItemId: 'item-1')]);
      expect(opportunities, hasLength(1));
      expect(opportunities.single.orderId, 'order-1');
      expect(opportunities.single.orderItemId, 'item-1');
    });

    test('allows the optional orderItemId to be null', () async {
      final service = _FakeReputationReviewsService();
      final container = ProviderContainer(
        overrides: [
          reputationReviewsServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      const request = OrderReviewOpportunityRequest(orderId: 'order-2');

      await container.read(orderReviewOpportunitiesProvider(request).future);

      expect(service.requests, [(orderId: 'order-2', orderItemId: null)]);
    });
  });
}
