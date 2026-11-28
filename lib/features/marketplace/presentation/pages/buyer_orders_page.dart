import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:famhub_app/core/router/route_names.dart';
import 'package:famhub_app/core/session/session_provider.dart';
import 'package:famhub_app/shared/layouts/responsive_wrappers_widget.dart';
import 'package:famhub_app/shared/widgets/headers/module_header_widget.dart';
import 'package:famhub_app/shared/widgets/states/empty_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/error_state_widget.dart';
import 'package:famhub_app/shared/widgets/states/loading_state_widget.dart';

import '../../application/providers/marketplace_provider.dart';
import '../../domain/models/marketplace_order.dart';

class BuyerOrdersPage extends ConsumerWidget {
  const BuyerOrdersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isAuthenticatedProvider)) {
      return const ResponsiveWrapper(
        child: EmptyStateWidget(
          icon: Icons.receipt_long_outlined,
          title: 'Sign in to view orders',
          subtitle: 'Your buyer orders appear here after you sign in.',
        ),
      );
    }

    final ordersAsync = ref.watch(buyerOrdersProvider);

    return ResponsiveWrapper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          ModuleHeaderWidget(
            title: 'My Orders',
            subtitle: 'Purchases and delivery status',
            trailingIcon: Icons.refresh,
            onTrailingTap: () => ref.invalidate(buyerOrdersProvider),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ordersAsync.when(
              loading: () =>
                  const LoadingStateWidget(message: 'Loading your orders...'),
              error: (error, _) => ErrorStateWidget(
                title: 'Could Not Load Orders',
                message: 'Your orders could not be loaded.',
                retryLabel: 'Retry',
                onRetry: () => ref.invalidate(buyerOrdersProvider),
                detailedError: error.toString(),
              ),
              data: (orders) {
                if (orders.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: () => _refresh(ref),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 80),
                        EmptyStateWidget(
                          icon: Icons.receipt_long_outlined,
                          title: 'No orders yet',
                          subtitle: 'Orders you place will appear here.',
                        ),
                      ],
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () => _refresh(ref),
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: orders.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final order = orders[index];
                      return _OrderCard(
                        order: order,
                        onTap: () => context.push(
                          AppRoutes.marketplaceOrderDetailLocation(order.id),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(buyerOrdersProvider);
    try {
      await ref.read(buyerOrdersProvider.future);
    } catch (_) {
      // The AsyncValue error state is the user-visible failure path.
    }
  }
}

class _OrderCard extends StatelessWidget {
  final MarketplaceOrder order;
  final VoidCallback onTap;

  const _OrderCard({required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Order ${order.id}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    order.status.label,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${_formatAmount(order.currency, order.totalAmount)}'
                ' · ${_formatDate(context, order.createdAt)}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 4),
              Text(
                'Seller ref: ${_shortReference(order.sellerEntityId)}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatAmount(String currency, double amount) =>
    '$currency ${amount.toStringAsFixed(2)}';

String _formatDate(BuildContext context, DateTime? value) {
  if (value == null) return 'Date unavailable';
  return MaterialLocalizations.of(context).formatMediumDate(value.toLocal());
}

String _shortReference(String value) {
  if (value.isEmpty) return 'unknown';
  return value.length <= 12 ? value : '${value.substring(0, 8)}…';
}
