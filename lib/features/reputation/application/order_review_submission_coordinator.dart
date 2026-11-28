import '../domain/models/order_review_opportunity.dart';
import '../infrastructure/reputation_reviews_service.dart';

/// Chooses the correct verified submission boundary for one opportunity.
///
/// An existing unverified rating/review is never edited or used as an
/// engagement identifier. Only backend-issued opportunity IDs and engagement
/// IDs are passed to the reputation service.
class OrderReviewSubmissionCoordinator {
  final ReputationReviewsService service;

  const OrderReviewSubmissionCoordinator(this.service);

  Future<void> submitRating({
    required OrderReviewOpportunity opportunity,
    required int rating,
  }) async {
    final verifiedRatingId = opportunity.verifiedRatingId;
    if (verifiedRatingId != null) {
      await service.editRating(ratingId: verifiedRatingId, rating: rating);
      return;
    }

    await service.submitRating(
      subjectId: opportunity.subjectId,
      rating: rating,
      engagementId: opportunity.engagementId,
    );
  }

  Future<void> submitReview({
    required OrderReviewOpportunity opportunity,
    required String body,
    String? title,
    required String publicIdentityMode,
  }) async {
    final verifiedReviewId = opportunity.verifiedReviewId;
    if (verifiedReviewId != null) {
      await service.editReview(
        reviewId: verifiedReviewId,
        body: body,
        title: title,
        ratingId: opportunity.verifiedRatingId,
        publicIdentityMode: publicIdentityMode,
      );
      return;
    }

    await service.submitReview(
      subjectId: opportunity.subjectId,
      body: body,
      title: title,
      ratingId: opportunity.verifiedRatingId,
      engagementId: opportunity.engagementId,
      publicIdentityMode: publicIdentityMode,
    );
  }
}
