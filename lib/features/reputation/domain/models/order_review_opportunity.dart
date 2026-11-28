class OrderReviewOpportunity {
  final String orderId;
  final String? orderItemId;
  final String opportunityKind;
  final String engagementId;
  final String subjectId;
  final String sellerSubjectId;
  final String sellerEntityId;
  final String? listingId;
  final String? productId;
  final String? variantId;
  final List<String> orderItemIds;
  final String? unverifiedRatingId;
  final int? unverifiedRating;
  final String? unverifiedRatingVerificationStatus;
  final String? verifiedRatingId;
  final int? verifiedRating;
  final String? verifiedRatingVerificationStatus;
  final String? unverifiedReviewId;
  final String? unverifiedReviewVerificationStatus;
  final String? verifiedReviewId;
  final String? verifiedReviewVerificationStatus;

  const OrderReviewOpportunity({
    required this.orderId,
    required this.orderItemId,
    required this.opportunityKind,
    required this.engagementId,
    required this.subjectId,
    required this.sellerSubjectId,
    required this.sellerEntityId,
    required this.listingId,
    required this.productId,
    required this.variantId,
    required this.orderItemIds,
    required this.unverifiedRatingId,
    required this.unverifiedRating,
    required this.unverifiedRatingVerificationStatus,
    required this.verifiedRatingId,
    required this.verifiedRating,
    required this.verifiedRatingVerificationStatus,
    required this.unverifiedReviewId,
    required this.unverifiedReviewVerificationStatus,
    required this.verifiedReviewId,
    required this.verifiedReviewVerificationStatus,
  });

  bool get isSellerOpportunity => opportunityKind == 'seller';

  bool get isProductOpportunity => opportunityKind == 'product';

  factory OrderReviewOpportunity.fromJson(Map<String, dynamic> json) {
    final rawOrderItemIds = json['order_item_ids'];

    return OrderReviewOpportunity(
      orderId: _requiredId(json['order_id']),
      orderItemId: _optionalId(json['order_item_id']),
      opportunityKind: json['opportunity_kind']?.toString() ?? '',
      engagementId: _requiredId(json['engagement_id']),
      subjectId: _requiredId(json['subject_id']),
      sellerSubjectId: _requiredId(json['seller_subject_id']),
      sellerEntityId: _requiredId(json['seller_entity_id']),
      listingId: _optionalId(json['listing_id']),
      productId: _optionalId(json['product_id']),
      variantId: _optionalId(json['variant_id']),
      orderItemIds: rawOrderItemIds is List
          ? rawOrderItemIds
                .where((value) => value != null)
                .map((value) => value.toString())
                .toList(growable: false)
          : const [],
      unverifiedRatingId: _optionalId(json['unverified_rating_id']),
      unverifiedRating: _optionalInt(json['unverified_rating']),
      unverifiedRatingVerificationStatus: _optionalId(
        json['unverified_rating_verification_status'],
      ),
      verifiedRatingId: _optionalId(json['verified_rating_id']),
      verifiedRating: _optionalInt(json['verified_rating']),
      verifiedRatingVerificationStatus: _optionalId(
        json['verified_rating_verification_status'],
      ),
      unverifiedReviewId: _optionalId(json['unverified_review_id']),
      unverifiedReviewVerificationStatus: _optionalId(
        json['unverified_review_verification_status'],
      ),
      verifiedReviewId: _optionalId(json['verified_review_id']),
      verifiedReviewVerificationStatus: _optionalId(
        json['verified_review_verification_status'],
      ),
    );
  }

  static String _requiredId(Object? value) => value?.toString() ?? '';

  static String? _optionalId(Object? value) {
    final text = value?.toString();
    return text == null || text.isEmpty ? null : text;
  }

  static int? _optionalInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }
}
