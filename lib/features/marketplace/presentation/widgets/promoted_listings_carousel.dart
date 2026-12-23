import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/entities/listing.dart';
import 'listing_tile.dart';

/// Shared circular promoted-listings carousel for Home and Marketplace.
/// The compact homepage layout preserves its existing density; the full
/// Marketplace layout leads with the first listing and adapts to screen width.
class PromotedListingsCarousel extends StatefulWidget {
  final List<Listing> listings;
  final bool compact;

  const PromotedListingsCarousel({
    super.key,
    required this.listings,
    this.compact = false,
  });

  @override
  State<PromotedListingsCarousel> createState() =>
      _PromotedListingsCarouselState();
}

class _PromotedListingsCarouselState extends State<PromotedListingsCarousel> {
  static const _initialVirtualPage = 10000;
  static const _compactViewportFraction = 0.30;
  static const _mobileViewportFraction = 0.44;
  static const _desktopViewportFraction = 0.24;
  static const _rotationInterval = Duration(seconds: 5);
  static const _resumeDelay = Duration(seconds: 6);

  late PageController _pageController;
  double _viewportFraction = _compactViewportFraction;
  Timer? _rotationTimer;
  int _activeIndex = 0;
  int _activeVirtualPage = _initialVirtualPage;
  bool _reducedMotion = false;
  bool _hasConfiguredMotion = false;
  bool _isInteracting = false;

  @override
  void initState() {
    super.initState();
    final initialPage = _startingPage;
    _activeIndex = widget.listings.isEmpty
        ? 0
        : initialPage % widget.listings.length;
    _activeVirtualPage = initialPage;
    _pageController = PageController(
      initialPage: initialPage,
      viewportFraction: _viewportFraction,
    );
  }

  int get _startingPage {
    if (widget.compact || widget.listings.isEmpty) {
      return _initialVirtualPage;
    }
    return _initialVirtualPage - (_initialVirtualPage % widget.listings.length);
  }

  double _desiredViewportFraction() {
    if (widget.compact) return _compactViewportFraction;
    final width = MediaQuery.sizeOf(context).width;
    final normalCardWidth = width < 420 ? 142.0 : 176.0;
    const carouselCardSpacing = 12.0;
    final densityLimit = width < 600
        ? _mobileViewportFraction
        : _desktopViewportFraction;
    return densityLimit
        .clamp(0.0, (normalCardWidth + carouselCardSpacing) / width)
        .toDouble();
  }

  void _updateViewportFraction() {
    final nextFraction = _desiredViewportFraction();
    if (nextFraction == _viewportFraction) return;

    final initialPage = _pageController.hasClients
        ? _currentVirtualPage
        : _startingPage;
    final oldController = _pageController;
    _viewportFraction = nextFraction;
    _pageController = PageController(
      initialPage: initialPage,
      viewportFraction: nextFraction,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldController.dispose();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateViewportFraction();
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
    _updateViewportFraction();
    if (widget.listings.isEmpty) {
      _activeIndex = 0;
      _activeVirtualPage = _initialVirtualPage;
      _cancelRotation();
      return;
    }

    if (!widget.compact &&
        oldWidget.listings.isEmpty &&
        widget.listings.isNotEmpty) {
      _activeIndex = 0;
      final firstPage = _startingPage;
      _activeVirtualPage = firstPage;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(firstPage);
      } else {
        final oldController = _pageController;
        _pageController = PageController(
          initialPage: firstPage,
          viewportFraction: _viewportFraction,
        );
        oldController.dispose();
      }
      _scheduleRotation();
      return;
    }

    _activeVirtualPage = _currentVirtualPage;
    _activeIndex = _activeVirtualPage % widget.listings.length;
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
    final currentPage = _currentVirtualPage;
    _pageController.animateToPage(
      currentPage + 1,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOutCubic,
    );
    _scheduleRotation();
  }

  int get _currentVirtualPage => _pageController.hasClients
      ? (_pageController.page?.round() ?? _initialVirtualPage)
      : _initialVirtualPage;

  void _onPageChanged(int virtualIndex) {
    final index = virtualIndex % widget.listings.length;
    if (_activeVirtualPage == virtualIndex && _activeIndex == index) return;
    setState(() {
      _activeVirtualPage = virtualIndex;
      _activeIndex = index;
    });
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
    final screenWidth = MediaQuery.sizeOf(context).width;
    final standardCardWidth = screenWidth < 420 ? 142.0 : 176.0;
    final standardImageHeight = (standardCardWidth / 1.35).clamp(108.0, 152.0);
    final standardCardHeight = standardImageHeight + 74;
    final carouselHeight = widget.compact ? 168.0 : standardCardHeight * 1.07;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: carouselHeight,
          child: Listener(
            onPointerDown: _onPointerDown,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerUp,
            child: PageView.builder(
              controller: _pageController,
              // No itemCount: virtual pages repeat the finite listing set
              // continuously, so reaching either end never exposes a gap.
              onPageChanged: _onPageChanged,
              physics: const BouncingScrollPhysics(),
              itemBuilder: (context, virtualIndex) {
                final listingIndex = virtualIndex % widget.listings.length;
                return AnimatedBuilder(
                  animation: _pageController,
                  child: widget.compact
                      ? Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 4,
                          ),
                          child: ListingTile(
                            listing: widget.listings[listingIndex],
                            compact: true,
                            showPromotedBadge: true,
                            loadImage: true,
                          ),
                        )
                      : Center(
                          child: SizedBox(
                            width: standardCardWidth,
                            height: standardCardHeight,
                            child: ListingTile(
                              listing: widget.listings[listingIndex],
                              showPromotedBadge: true,
                              smallPromotedBadge: true,
                              loadImage: true,
                            ),
                          ),
                        ),
                  builder: (context, child) {
                    var distance = 1.0;
                    if (_pageController.hasClients &&
                        _pageController.position.haveDimensions) {
                      final page =
                          _pageController.page ??
                          _pageController.initialPage.toDouble();
                      distance = (page - virtualIndex)
                          .abs()
                          .clamp(0.0, 1.0)
                          .toDouble();
                    }
                    if (widget.compact) {
                      return Transform.scale(
                        scale: 1.04 - (distance * 0.12),
                        alignment: Alignment.bottomCenter,
                        child: child,
                      );
                    }

                    return AnimatedScale(
                      scale: virtualIndex == _activeVirtualPage ? 1.07 : 0.86,
                      duration: const Duration(milliseconds: 180),
                      alignment: Alignment.center,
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
