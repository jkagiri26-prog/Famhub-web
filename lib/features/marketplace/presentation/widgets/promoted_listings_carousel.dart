import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/entities/listing.dart';
import 'listing_tile.dart';

/// Center-focused homepage preview with an effectively endless circular loop.
/// Standard Marketplace card sizing is retained; only carousel motion differs.
class PromotedListingsCarousel extends StatefulWidget {
  final List<Listing> listings;

  const PromotedListingsCarousel({
    super.key,
    required this.listings,
  });

  @override
  State<PromotedListingsCarousel> createState() =>
      _PromotedListingsCarouselState();
}

class _PromotedListingsCarouselState extends State<PromotedListingsCarousel> {
  static const _rotationInterval = Duration(seconds: 5);
  static const _resumeDelay = Duration(seconds: 6);
  static const _initialVirtualPage = 10000;

  late final PageController _pageController;
  Timer? _rotationTimer;
  int _activeIndex = 0;
  bool _reducedMotion = false;
  bool _hasConfiguredMotion = false;
  bool _isInteracting = false;

  @override
  void initState() {
    super.initState();
    _activeIndex = widget.listings.isEmpty
        ? 0
        : _initialVirtualPage % widget.listings.length;
    _pageController = PageController(
      initialPage: _initialVirtualPage,
      viewportFraction: 0.34,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shouldReduceMotion = MediaQuery.of(context).disableAnimations;
    if (!_hasConfiguredMotion || _reducedMotion != shouldReduceMotion) {
      _hasConfiguredMotion = true;
      _reducedMotion = shouldReduceMotion;
      if (_reducedMotion) {
        _cancelRotation();
      } else {
        _scheduleRotation();
      }
    }
  }

  @override
  void didUpdateWidget(covariant PromotedListingsCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.listings.isEmpty) {
      _activeIndex = 0;
      _cancelRotation();
      return;
    }

    final currentPage = _pageController.hasClients
        ? (_pageController.page?.round() ?? _initialVirtualPage)
        : _initialVirtualPage;
    _activeIndex = currentPage % widget.listings.length;
    _scheduleRotation();
  }

  @override
  void dispose() {
    _cancelRotation();
    _pageController.dispose();
    super.dispose();
  }

  void _cancelRotation() {
    _rotationTimer?.cancel();
    _rotationTimer = null;
  }

  void _scheduleRotation({Duration delay = _rotationInterval}) {
    _cancelRotation();
    if (!mounted ||
        _reducedMotion ||
        _isInteracting ||
        widget.listings.length < 2) {
      return;
    }
    _rotationTimer = Timer(delay, _advance);
  }

  void _advance() {
    if (!mounted || !_pageController.hasClients || widget.listings.length < 2) {
      return;
    }
    final currentPage =
        _pageController.page?.round() ?? _initialVirtualPage;
    _pageController.animateToPage(
      currentPage + 1,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOutCubic,
    );
    _scheduleRotation();
  }

  void _onPageChanged(int virtualIndex) {
    if (widget.listings.isEmpty) return;
    final nextActiveIndex = virtualIndex % widget.listings.length;
    if (_activeIndex == nextActiveIndex) return;
    setState(() => _activeIndex = nextActiveIndex);
    if (!_isInteracting) _scheduleRotation();
  }

  void _onPointerDown(PointerDownEvent event) {
    _isInteracting = true;
    _cancelRotation();
  }

  void _onPointerUp(PointerEvent event) {
    _isInteracting = false;
    _scheduleRotation(delay: _resumeDelay);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.listings.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 194,
          child: Listener(
            onPointerDown: _onPointerDown,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerUp,
            child: PageView.builder(
              controller: _pageController,
              // A null itemCount lets PageView continue in either direction.
              // Modulo indexing repeats the listings without a reset jump.
              onPageChanged: _onPageChanged,
              physics: const BouncingScrollPhysics(),
              itemBuilder: (context, virtualIndex) {
                final listingIndex = virtualIndex % widget.listings.length;
                return AnimatedBuilder(
                  animation: _pageController,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 4,
                    ),
                    child: ListingTile(
                      listing: widget.listings[listingIndex],
                      compact: false,
                      showPromotedBadge: true,
                    ),
                  ),
                  builder: (context, child) {
                    var distance = 1.0;
                    if (_pageController.hasClients &&
                        _pageController.position.haveDimensions) {
                      final page = _pageController.page ??
                          _pageController.initialPage.toDouble();
                      distance =
                          (page - virtualIndex).abs().clamp(0.0, 1.0).toDouble();
                    }
                    final scale = 1.04 - (distance * 0.12);
                    return Transform.scale(
                      scale: scale,
                      alignment: Alignment.bottomCenter,
                      child: child,
                    );
                  },
                );
              },
            ),
          ),
        ),
        if (widget.listings.length > 1) ...[
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.listings.length, (index) {
              final selected = index == _activeIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: selected ? 17 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(8),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}
