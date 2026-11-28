import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/core/session/session_provider.dart';
import 'package:famhub_app/features/reputation/application/providers/reputation_reviews_providers.dart';
import 'package:famhub_app/features/reputation/domain/models/order_review_opportunity.dart';
import 'package:famhub_app/features/reputation/presentation/widgets/order_review_opportunity_card.dart';
import 'package:famhub_app/shared/layouts/responsive_wrappers_widget.dart';
import 'package:famhub_app/shared/widgets/headers/module_header_widget.dart';
import 'package:famhub_app/shared/widgets/states/empty_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/error_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/loading_state_widget.dart';

import '../../application/providers/marketplace_provider.dart';
import '../../domain/models/buyer_order_item.dart';
import '../../domain/models/marketplace_order.dart';

class BuyerOrderDetailPage extends ConsumerWidget {
  final String orderId;

  const BuyerOrderDetailPage({super.key, required this.orderId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isAuthenticatedProvider)) {
      return const ResponsiveWrapper(
        child: EmptyStateWidget(
          icon: Icons.receipt_long_outlined,
          title: 'Sign in to view this order',
          subtitle: 'Order details are available to the authenticated buyer.',
        ),
      );
    }

    final request = OrderReviewOpportunityRequest(orderId: orderId);
    final orderAsync = ref.watch(buyerOrderDetailsProvider(orderId));
    final itemsAsync = ref.watch(buyerOrderItemsProvider(orderId));
    final opportunitiesAsync = ref.watch(
      orderReviewOpportunitiesProvider(request),
    );

    return ResponsiveWrapper(
      child: orderAsync.when(
        loading: () => const LoadingStateWidget(message: 'Loading order...'),
        error: (error, _) => ErrorStateWidget(
          title: 'Could Not Load Order',
          message: 'This order could not be loaded.',
          retryLabel: 'Retry',
          onRetry: () => ref.invalidate(buyerOrderDetailsProvider(orderId)),
          detailedError: error.toString(),
        ),
        data: (order) {
          if (order == null) {
            return const EmptyStateWidget(
              icon: Icons.search_off,
              title: 'Order not found',
              subtitle: 'This order is unavailable or does not belong to you.',
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              ModuleHeaderWidget(
                title: 'Order details',
                subtitle: 'Order ${_shortReference(order.id)}',
                trailingIcon: Icons.refresh,
                onTrailingTap: () {
                  ref.invalidate(buyerOrderDetailsProvider(orderId));
                  ref.invalidate(buyerOrderItemsProvider(orderId));
                  ref.invalidate(orderReviewOpportunitiesProvider(request));
                },
              ),
              const SizedBox(height: 12),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(buyerOrderDetailsProvider(orderId));
                    ref.invalidate(buyerOrderItemsProvider(orderId));
                    ref.invalidate(orderReviewOpportunitiesProvider(request));
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      _OrderHeaderCard(order: order),
                      const SizedBox(height: 16),
                      const _SectionTitle('Items'),
                      const SizedBox(height: 6),
                      itemsAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(12),
                          child: LinearProgressIndicator(),
                        ),
                        error: (error, _) => ErrorStateWidget(
                          title: 'Could Not Load Items',
                          message: 'Order items could not be loaded.',
                          retryLabel: 'Retry',
                          onRetry: () =>
                              ref.invalidate(buyerOrderItemsProvider(orderId)),
                          detailedError: error.toString(),
                        ),
                        data: (items) =>
                            _ItemsList(items: items, currency: order.currency),
                      ),
                      const SizedBox(height: 16),
                      const _SectionTitle('Reviews'),
                      const SizedBox(height: 6),
                      opportunitiesAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(12),
                          child: LinearProgressIndicator(),
                        ),
                        error: (error, _) => ErrorStateWidget(
                          title: 'Could Not Load Review Options',
                          message: 'Review options could not be loaded.',
                          retryLabel: 'Retry',
                          onRetry: () => ref.invalidate(
                            orderReviewOpportunitiesProvider(request),
                          ),
                          detailedError: error.toString(),
                        ),
                        data: (opportunities) => _OpportunitiesSection(
                          opportunities: opportunities,
                          onSubmitted: () => ref.invalidate(
                            orderReviewOpportunitiesProvider(request),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _OrderHeaderCard extends StatelessWidget {
  final MarketplaceOrder order;

  const _OrderHeaderCard({required this.order});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _InfoRow('Order', order.id),
            _InfoRow('Status', order.status.label),
            _InfoRow('Created', _formatDate(context, order.createdAt)),
            _InfoRow('Updated', _formatDate(context, order.updatedAt)),
            _InfoRow(
              'Total',
              '${order.currency} ${order.totalAmount.toStringAsFixed(2)}',
            ),
            _InfoRow('Seller reference', _shortReference(order.sellerEntityId)),
            _InfoRow('Listing reference', _shortReference(order.listingId)),
          ],
        ),
      ),
    );
  }
}

class _ItemsList extends StatelessWidget {
  final List<BuyerOrderItem> items;
  final String currency;

  const _ItemsList({required this.items, required this.currency});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Text(
        'No item lines were returned for this order.',
        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
      );
    }

    return Column(
      children: [
        for (final item in items)
          _BuyerOrderItemCard(item: item, currency: currency),
      ],
    );
  }
}

class _BuyerOrderItemCard extends StatelessWidget {
  final BuyerOrderItem item;
  final String currency;

  const _BuyerOrderItemCard({required this.item, required this.currency});

  @override
  Widget build(BuildContext context) {
    final unit = item.unitText ?? item.unitId;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Item ${_shortReference(item.id)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            _InfoRow(
              'Quantity',
              unit == null
                  ? item.quantity.toStringAsFixed(2)
                  : '${item.quantity.toStringAsFixed(2)} $unit',
            ),
            _InfoRow('Unit price', _amountOrDash(currency, item.pricePerUnit)),
            _InfoRow('Line total', _amountOrDash(currency, item.totalAmount)),
            if (item.listingId != null)
              _InfoRow('Listing reference', _shortReference(item.listingId!)),
            if (item.productId != null)
              _InfoRow('Product reference', _shortReference(item.productId!)),
            if (item.variantId != null)
              _InfoRow('Variant reference', _shortReference(item.variantId!)),
          ],
        ),
      ),
    );
  }
}

class _OpportunitiesSection extends StatelessWidget {
  final List<OrderReviewOpportunity> opportunities;
  final VoidCallback onSubmitted;

  const _OpportunitiesSection({
    required this.opportunities,
    required this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    if (opportunities.isEmpty) {
      return Text(
        'No review opportunity is available for this order.',
        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
      );
    }

    final seller = opportunities
        .where((opportunity) => opportunity.isSellerOpportunity)
        .toList(growable: false);
    final product = opportunities
        .where((opportunity) => opportunity.isProductOpportunity)
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (seller.isNotEmpty) ...[
          const _SubsectionTitle('Seller'),
          for (final opportunity in seller)
            OrderReviewOpportunityCard(
              opportunity: opportunity,
              onSubmitted: onSubmitted,
            ),
        ],
        if (product.isNotEmpty) ...[
          const _SubsectionTitle('Products'),
          for (final opportunity in product)
            OrderReviewOpportunityCard(
              opportunity: opportunity,
              onSubmitted: onSubmitted,
            ),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    );
  }
}

class _SubsectionTitle extends StatelessWidget {
  final String title;

  const _SubsectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Text(
        title,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }
}

String _amountOrDash(String currency, double? amount) {
  return amount == null ? '—' : '$currency ${amount.toStringAsFixed(2)}';
}

String _formatDate(BuildContext context, DateTime? value) {
  if (value == null) return '—';
  return MaterialLocalizations.of(context).formatMediumDate(value.toLocal());
}

String _shortReference(String value) {
  if (value.isEmpty) return 'unknown';
  return value.length <= 12 ? value : '${value.substring(0, 8)}…';
}
