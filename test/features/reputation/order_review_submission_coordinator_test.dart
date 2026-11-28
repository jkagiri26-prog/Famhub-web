import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:famhub_app/features/reputation/application/order_review_submission_coordinator.dart';
import 'package:famhub_app/features/reputation/domain/models/order_review_opportunity.dart';
import 'package:famhub_app/features/reputation/infrastructure/reputation_reviews_service.dart';

class _FakeReputationReviewsService extends ReputationReviewsService {
  _FakeReputationReviewsService()
    : super(client: SupabaseClient('https://example.invalid', 'test-key'));

  final List<({String subjectId, int rating, String? engagementId})>
  submittedRatings = [];
  final List<({String ratingId, int rating})> editedRatings = [];
  final List<
    ({
      String subjectId,
      String body,
      String? title,
      String? ratingId,
      String? engagementId,
      String publicIdentityMode,
    })
  >
  submittedReviews = [];
  final List<
    ({
      String reviewId,
      String body,
      String? title,
      String? ratingId,
      String publicIdentityMode,
    })
  >
  editedReviews = [];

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

  @override
  Future<void> editRating({
    required String ratingId,
    required int rating,
  }) async {
    editedRatings.add((ratingId: ratingId, rating: rating));
  }

  @override
  Future<void> submitReview({
    required String subjectId,
    required String body,
    String? title,
    String? ratingId,
    String? engagementId,
    String publicIdentityMode = 'display_name',
  }) async {
    submittedReviews.add((
      subjectId: subjectId,
      body: body,
      title: title,
      ratingId: ratingId,
      engagementId: engagementId,
      publicIdentityMode: publicIdentityMode,
    ));
  }

  @override
  Future<void> editReview({
    required String reviewId,
    required String body,
    String? title,
    String? ratingId,
    String publicIdentityMode = 'display_name',
  }) async {
    editedReviews.add((
      reviewId: reviewId,
      body: body,
      title: title,
      ratingId: ratingId,
      publicIdentityMode: publicIdentityMode,
    ));
  }
}

OrderReviewOpportunity _opportunity({
  String? unverifiedRatingId,
  String? verifiedRatingId,
  String? unverifiedReviewId,
  String? verifiedReviewId,
}) {
  return OrderReviewOpportunity(
    orderId: 'order-1',
    orderItemId: 'item-1',
    opportunityKind: 'product',
    engagementId: 'backend-engagement-1',
    subjectId: 'backend-subject-1',
    sellerSubjectId: 'backend-seller-subject-1',
    sellerEntityId: 'seller-entity-1',
    listingId: 'listing-1',
    productId: 'product-1',
    variantId: 'variant-1',
    orderItemIds: const ['item-1'],
    unverifiedRatingId: unverifiedRatingId,
    unverifiedRating: unverifiedRatingId == null ? null : 2,
    unverifiedRatingVerificationStatus: unverifiedRatingId == null
        ? null
        : 'unverified',
    verifiedRatingId: verifiedRatingId,
    verifiedRating: verifiedRatingId == null ? null : 5,
    verifiedRatingVerificationStatus: verifiedRatingId == null
        ? null
        : 'verified',
    unverifiedReviewId: unverifiedReviewId,
    unverifiedReviewVerificationStatus: unverifiedReviewId == null
        ? null
        : 'unverified',
    verifiedReviewId: verifiedReviewId,
    verifiedReviewVerificationStatus: verifiedReviewId == null
        ? null
        : 'verified',
  );
}

void main() {
  group('contextual rating action', () {
    test('creates verified rating when only unverified exists', () async {
      final service = _FakeReputationReviewsService();
      final coordinator = OrderReviewSubmissionCoordinator(service);

      await coordinator.submitRating(
        opportunity: _opportunity(unverifiedRatingId: 'unverified-rating'),
        rating: 4,
      );

      expect(service.editedRatings, isEmpty);
      expect(service.submittedRatings.single.subjectId, 'backend-subject-1');
      expect(service.submittedRatings.single.rating, 4);
      expect(
        service.submittedRatings.single.engagementId,
        'backend-engagement-1',
      );
    });

    test('edits verified rating when verified exists', () async {
      final service = _FakeReputationReviewsService();
      final coordinator = OrderReviewSubmissionCoordinator(service);

      await coordinator.submitRating(
        opportunity: _opportunity(verifiedRatingId: 'verified-rating'),
        rating: 3,
      );

      expect(service.submittedRatings, isEmpty);
      expect(service.editedRatings.single.ratingId, 'verified-rating');
      expect(service.editedRatings.single.rating, 3);
    });

    test('edits only verified rating when both exist', () async {
      final service = _FakeReputationReviewsService();
      final coordinator = OrderReviewSubmissionCoordinator(service);

      await coordinator.submitRating(
        opportunity: _opportunity(
          unverifiedRatingId: 'unverified-rating',
          verifiedRatingId: 'verified-rating',
        ),
        rating: 5,
      );

      expect(service.submittedRatings, isEmpty);
      expect(service.editedRatings.single.ratingId, 'verified-rating');
    });

    test('creates verified rating when neither exists', () async {
      final service = _FakeReputationReviewsService();
      final coordinator = OrderReviewSubmissionCoordinator(service);

      await coordinator.submitRating(opportunity: _opportunity(), rating: 5);

      expect(service.editedRatings, isEmpty);
      expect(
        service.submittedRatings.single.engagementId,
        'backend-engagement-1',
      );
      expect(service.submittedRatings.single.subjectId, 'backend-subject-1');
    });
  });

  group('contextual review action', () {
    test(
      'creates review with engagement when only unverified exists',
      () async {
        final service = _FakeReputationReviewsService();
        final coordinator = OrderReviewSubmissionCoordinator(service);

        await coordinator.submitReview(
          opportunity: _opportunity(unverifiedReviewId: 'unverified-review'),
          body: 'My verified review.',
          publicIdentityMode: 'display_name',
        );

        expect(service.editedReviews, isEmpty);
        expect(service.submittedReviews.single.subjectId, 'backend-subject-1');
        expect(
          service.submittedReviews.single.engagementId,
          'backend-engagement-1',
        );
        expect(service.submittedReviews.single.ratingId, isNull);
      },
    );

    test('edits verified review when verified exists', () async {
      final service = _FakeReputationReviewsService();
      final coordinator = OrderReviewSubmissionCoordinator(service);

      await coordinator.submitReview(
        opportunity: _opportunity(verifiedReviewId: 'verified-review'),
        body: 'Edited verified review.',
        publicIdentityMode: 'anonymous',
      );

      expect(service.submittedReviews, isEmpty);
      expect(service.editedReviews.single.reviewId, 'verified-review');
      expect(service.editedReviews.single.publicIdentityMode, 'anonymous');
    });

    test('edits only verified review when both exist', () async {
      final service = _FakeReputationReviewsService();
      final coordinator = OrderReviewSubmissionCoordinator(service);

      await coordinator.submitReview(
        opportunity: _opportunity(
          unverifiedReviewId: 'unverified-review',
          verifiedReviewId: 'verified-review',
        ),
        body: 'Verified only.',
        publicIdentityMode: 'display_name',
      );

      expect(service.submittedReviews, isEmpty);
      expect(service.editedReviews.single.reviewId, 'verified-review');
    });

    test('creates review when neither exists', () async {
      final service = _FakeReputationReviewsService();
      final coordinator = OrderReviewSubmissionCoordinator(service);

      await coordinator.submitReview(
        opportunity: _opportunity(),
        body: 'New verified review.',
        title: 'Title',
        publicIdentityMode: 'display_name',
      );

      expect(service.editedReviews, isEmpty);
      expect(
        service.submittedReviews.single.engagementId,
        'backend-engagement-1',
      );
      expect(service.submittedReviews.single.title, 'Title');
    });
  });
}
