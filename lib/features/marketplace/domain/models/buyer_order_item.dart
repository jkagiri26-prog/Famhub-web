class BuyerOrderItem {
  final String id;
  final String orderId;
  final String? listingId;
  final String? productId;
  final String? variantId;
  final String? unitId;
  final String? unitText;
  final double quantity;
  final double? pricePerUnit;
  final double? totalAmount;
  final DateTime? createdAt;

  const BuyerOrderItem({
    required this.id,
    required this.orderId,
    required this.listingId,
    required this.productId,
    required this.variantId,
    required this.unitId,
    required this.unitText,
    required this.quantity,
    required this.pricePerUnit,
    required this.totalAmount,
    required this.createdAt,
  });

  factory BuyerOrderItem.fromJson(Map<String, dynamic> json) {
    return BuyerOrderItem(
      id: json['id']?.toString() ?? '',
      orderId: json['order_id']?.toString() ?? '',
      listingId: _asOptionalId(json['listing_id']),
      productId: _asOptionalId(json['product_id']),
      variantId: _asOptionalId(json['variant_id']),
      unitId: _asOptionalId(json['unit_id']),
      unitText: _asOptionalId(json['unit']),
      quantity: _asDouble(json['quantity']) ?? 0,
      pricePerUnit: _asDouble(json['price_per_unit']),
      totalAmount: _asDouble(json['total_amount']),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }

  static String? _asOptionalId(Object? value) {
    final text = value?.toString();
    return text == null || text.isEmpty ? null : text;
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }
}
