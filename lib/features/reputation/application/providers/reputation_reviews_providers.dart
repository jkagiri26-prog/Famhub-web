import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/order_review_opportunity.dart';
import '../../infrastructure/reputation_reviews_service.dart';
import '../order_review_submission_coordinator.dart';

final reputationReviewsServiceProvider = Provider<ReputationReviewsService>((
  ref,
) {
  return ReputationReviewsService();
});

class OrderReviewOpportunityRequest {
  final String orderId;
  final String? orderItemId;

  const OrderReviewOpportunityRequest({
    required this.orderId,
    this.orderItemId,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OrderReviewOpportunityRequest &&
          other.orderId == orderId &&
          other.orderItemId == orderItemId;

  @override
  int get hashCode => Object.hash(orderId, orderItemId);
}

final orderReviewSubmissionCoordinatorProvider =
    Provider<OrderReviewSubmissionCoordinator>((ref) {
      return OrderReviewSubmissionCoordinator(
        ref.watch(reputationReviewsServiceProvider),
      );
    });

final orderReviewOpportunitiesProvider =
    FutureProvider.family<
      List<OrderReviewOpportunity>,
      OrderReviewOpportunityRequest
    >((ref, request) {
      final service = ref.watch(reputationReviewsServiceProvider);
      return service.fetchOrderReviewOpportunities(
        orderId: request.orderId,
        orderItemId: request.orderItemId,
      );
    });
