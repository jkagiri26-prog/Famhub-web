import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/reputation_reviews_providers.dart';
import '../../domain/models/order_review_opportunity.dart';

class OrderReviewOpportunityCard extends ConsumerStatefulWidget {
  final OrderReviewOpportunity opportunity;
  final VoidCallback onSubmitted;

  const OrderReviewOpportunityCard({
    super.key,
    required this.opportunity,
    required this.onSubmitted,
  });

  @override
  ConsumerState<OrderReviewOpportunityCard> createState() =>
      _OrderReviewOpportunityCardState();
}

class _OrderReviewOpportunityCardState
    extends ConsumerState<OrderReviewOpportunityCard> {
  bool _busy = false;

  bool get _signedIn => ref.watch(reputationReviewsServiceProvider).isSignedIn;

  String get _heading => widget.opportunity.isSellerOpportunity
      ? 'Seller review'
      : 'Product review';

  String get _reference {
    final opportunity = widget.opportunity;
    if (opportunity.isSellerOpportunity) {
      return 'Seller reference: ${_shortId(opportunity.sellerEntityId)}';
    }
    return 'Product reference: '
        '${_shortId(opportunity.productId ?? opportunity.variantId ?? opportunity.subjectId)}';
  }

  Future<void> _submitRating() async {
    final opportunity = widget.opportunity;
    final initial =
        opportunity.verifiedRating ?? opportunity.unverifiedRating ?? 5;
    final rating = await _showRatingSheet(initial);
    if (rating == null) return;

    setState(() => _busy = true);
    try {
      await ref
          .read(orderReviewSubmissionCoordinatorProvider)
          .submitRating(opportunity: opportunity, rating: rating);
      if (!mounted) return;
      widget.onSubmitted();
      _showMessage('Verified rating saved.');
    } catch (error) {
      if (!mounted) return;
      _showMessage(_errorMessage('rating', error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitReview() async {
    final draft = await _showReviewSheet();
    if (draft == null) return;

    setState(() => _busy = true);
    try {
      await ref
          .read(orderReviewSubmissionCoordinatorProvider)
          .submitReview(
            opportunity: widget.opportunity,
            body: draft.body,
            title: draft.title,
            publicIdentityMode: draft.anonymous ? 'anonymous' : 'display_name',
          );
      if (!mounted) return;
      widget.onSubmitted();
      _showMessage('Verified review saved.');
    } catch (error) {
      if (!mounted) return;
      _showMessage(_errorMessage('review', error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _errorMessage(String target, Object error) {
    final text = error.toString();
    if (text.contains('REPUTATION_VERIFICATION_REJECTED')) {
      return 'This purchase is no longer eligible for a verified $target: $text';
    }
    return 'Could not save verified $target: $text';
  }

  @override
  Widget build(BuildContext context) {
    final opportunity = widget.opportunity;
    final hasVerifiedRating = opportunity.verifiedRatingId != null;
    final hasVerifiedReview = opportunity.verifiedReviewId != null;
    final hasUnverifiedRating = opportunity.unverifiedRatingId != null;
    final hasUnverifiedReview = opportunity.unverifiedReviewId != null;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_heading, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              _reference,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            if (hasVerifiedRating || hasVerifiedReview) ...[
              const SizedBox(height: 8),
              Text(
                'A verified submission is already recorded for this purchase.',
                style: TextStyle(fontSize: 12, color: Colors.green.shade800),
              ),
            ] else ...[
              const SizedBox(height: 8),
              Text(
                'This purchase is eligible for a verified submission. '
                'Existing unverified reviews remain separate.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            ],
            if (hasUnverifiedRating || hasUnverifiedReview)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'An earlier unverified submission is preserved and will not '
                  'be changed.',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ),
            if (_signedIn) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: _busy ? null : _submitRating,
                    icon: const Icon(Icons.star_outline, size: 18),
                    label: Text(
                      hasVerifiedRating
                          ? 'Edit verified rating'
                          : 'Rate purchase',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _submitReview,
                    icon: const Icon(Icons.rate_review_outlined, size: 18),
                    label: Text(
                      hasVerifiedReview
                          ? 'Edit verified review'
                          : 'Write verified review',
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<int?> _showRatingSheet(int initial) async {
    var selected = initial;
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Rate purchase',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                value: selected,
                decoration: const InputDecoration(labelText: 'Stars'),
                items: [
                  for (var star = 1; star <= 5; star++)
                    DropdownMenuItem(
                      value: star,
                      child: Text('$star star${star == 1 ? '' : 's'}'),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setModalState(() => selected = value);
                },
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, selected),
                  child: const Text('Save verified rating'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<_ReviewDraft?> _showReviewSheet() async {
    final titleController = TextEditingController();
    final bodyController = TextEditingController();
    var anonymous = false;
    String? bodyError;

    final result = await showModalBottomSheet<_ReviewDraft>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: StatefulBuilder(
          builder: (context, setModalState) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Write verified review',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleController,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Title (optional)',
                  ),
                ),
                TextField(
                  controller: bodyController,
                  minLines: 3,
                  maxLines: 8,
                  maxLength: 20000,
                  onChanged: (_) {
                    if (bodyError != null) {
                      setModalState(() => bodyError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Review',
                    errorText: bodyError,
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: anonymous,
                  onChanged: (value) =>
                      setModalState(() => anonymous = value ?? false),
                  title: const Text('Publish anonymously'),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      final body = bodyController.text.trim();
                      if (body.isEmpty) {
                        setModalState(() => bodyError = 'Enter a review.');
                        return;
                      }
                      Navigator.pop(
                        context,
                        _ReviewDraft(
                          title: titleController.text.trim().isEmpty
                              ? null
                              : titleController.text.trim(),
                          body: body,
                          anonymous: anonymous,
                        ),
                      );
                    },
                    child: const Text('Save verified review'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    titleController.dispose();
    bodyController.dispose();
    return result;
  }
}

class _ReviewDraft {
  final String? title;
  final String body;
  final bool anonymous;

  const _ReviewDraft({
    required this.title,
    required this.body,
    required this.anonymous,
  });
}

String _shortId(String value) {
  if (value.isEmpty) return 'unknown';
  return value.length <= 12 ? value : '${value.substring(0, 8)}…';
}
