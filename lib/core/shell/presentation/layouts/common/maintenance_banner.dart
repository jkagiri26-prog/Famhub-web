/// ============================================================
/// MAINTENANCE BANNER
/// ============================================================
///
/// Shows at the top of the shell when modules are in maintenance mode.
/// The shell wrapper hides it while vertically scrolling content and
/// reveals it again when the user returns to the top.
/// ============================================================
library;

import 'package:flutter/material.dart';
import 'dart:ui' as ui;

import '../../../../theme/shell_theme.dart';

/// ============================================================
/// MAINTENANCE BANNER
/// ============================================================
class MaintenanceBanner extends StatelessWidget {
  const MaintenanceBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<ShellThemeColors>()?.palette ??
        ShellTheme.defaultLight;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: palette.warningBg,
      child: Row(
        children: [
          Icon(
            Icons.engineering_outlined,
            size: 16,
            color: palette.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Some services are under maintenance and may be temporarily unavailable.',
              style: TextStyle(
                fontSize: 12,
                color: palette.warning,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Places the maintenance notice above shell content and lets it collapse
/// when any descendant vertical scrollable moves away from its top.
class MaintenanceBannerScrollWrapper extends StatefulWidget {
  const MaintenanceBannerScrollWrapper({
    super.key,
    required this.visible,
    required this.banner,
    required this.child,
  });

  final bool visible;
  final Widget banner;
  final Widget child;

  @override
  State<MaintenanceBannerScrollWrapper> createState() =>
      _MaintenanceBannerScrollWrapperState();
}

class _MaintenanceBannerScrollWrapperState
    extends State<MaintenanceBannerScrollWrapper> {
  bool _isScrolled = false;

  bool _handleScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification is! ScrollUpdateNotification &&
        notification is! OverscrollNotification) {
      return false;
    }

    final nextIsScrolled = notification.metrics.pixels > 0;
    if (nextIsScrolled != _isScrolled) {
      setState(() => _isScrolled = nextIsScrolled);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _handleScroll,
      child: Column(
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: widget.visible && !_isScrolled
                ? widget.banner
                : const SizedBox.shrink(),
          ),
          Expanded(child: widget.child),
        ],
      ),
    );
  }
}
