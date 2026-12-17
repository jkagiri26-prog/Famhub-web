/// ============================================================
/// Vunio HOME — Public ecosystem showcase for all visitors
/// ============================================================
///
/// 🧠 LOCATION CONTEXT:
///   features/guest/ = guest/exploration experience layer
///
/// ✅ Responsibilities:
///   - Showcase the entire ecosystem with attractive module cards
///   - Each module card includes short description and invitation
///   - Navigate to real module pages (with sample/public data)
///   - All visitors (unauthenticated) land here after "Continue Exploring"
///   - Authenticated users land here for ecosystem overview
///
/// ✅ ARCHITECTURE COMPLIANCE:
///   - No guest user profile — all visitors are anonymous
///   - No demo labels or "Demo Mode" distinctions on cards
///   - Uses the real module pages, only swapping data source
///   - Authentication prompt appears only on protected actions
///
/// ✅ ECOSYSTEM INCLUSIVITY:
///   - Serves all agricultural ecosystem participants:
///     Farmers, Traders, Buyers, Financial Institutions,
///     Logistics Providers, Agronomists, Cooperatives,
///     Processors, Exporters, Warehouse Operators, Investors
/// ============================================================
library famhub_app.features.guest.famhub_home_page;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:famhub_app/core/router/route_names.dart';
import 'package:famhub_app/core/context_engine/providers/context_provider.dart';
import 'package:famhub_app/core/session/app_session.dart';
import 'package:famhub_app/core/session/session_provider.dart';
import 'package:famhub_app/core/theme/shell_theme_provider.dart';
import 'package:famhub_app/core/workspace/application/workspace_catalog_provider.dart';
import 'package:famhub_app/core/workspace/application/workspace_dashboard_provider.dart';
import 'package:famhub_app/core/workspace/application/workspace_history_restore_coordinator.dart';
import 'package:famhub_app/core/workspace/domain/workspace_catalog_item.dart';
import 'package:famhub_app/features/workspace_context/application/entity_context_refresh.dart';
import 'package:famhub_app/shared/demo/demo_banner_widget.dart';
import 'package:famhub_app/features/auth/presentation/widgets/split_screen_hero.dart';
import 'package:famhub_app/features/weather/application/providers/weather_location_provider.dart';
import 'package:famhub_app/features/weather/presentation/widgets/weather_card.dart';

// Module page imports for direct navigation from Vunio Home
import 'package:famhub_app/features/farm_management/presentation/pages/farm_management_page.dart';
import 'package:famhub_app/features/farm_management/presentation/pages/guest_farm_management_workspace.dart';
import 'package:famhub_app/features/business_hub/presentation/pages/trader_workspace_gate.dart';
import 'package:famhub_app/features/marketplace/presentation/pages/marketplace_page.dart';
import 'package:famhub_app/features/knowledge_link/presentation/pages/knowledge_link_page.dart';
import 'package:famhub_app/features/financing/presentation/pages/financing_page.dart';
import 'package:famhub_app/features/logistics/presentation/pages/logistics_page.dart';
import 'package:famhub_app/features/farm_management/presentation/pages/farmer_advisor_page.dart';
import 'package:famhub_app/features/opportunities/presentation/pages/opportunities_page.dart';
import 'package:famhub_app/features/agribusiness/presentation/pages/agribusiness_page.dart';
import 'package:famhub_app/features/agri_connect/presentation/pages/agri_connect_page.dart';
import 'package:famhub_app/features/analytics/presentation/pages/analytics_page.dart';
import 'package:famhub_app/features/marketplace/presentation/pages/market_prices_page.dart';
import 'package:famhub_app/features/weather/presentation/pages/weather_page.dart';
import 'package:famhub_app/features/traceability/presentation/pages/traceability_page.dart';
import 'package:famhub_app/features/carbon_credit/presentation/pages/carbon_credit_page.dart';
import 'package:famhub_app/features/extension_services/presentation/pages/extension_services_page.dart';
import 'package:famhub_app/features/agri_tech_lab/presentation/pages/agri_tech_lab_page.dart';
import 'package:famhub_app/features/refferal_hub/presentation/pages/referral_hub_page.dart';
import 'package:famhub_app/features/reports/presentation/pages/reports_center_page.dart';

/// Module card data for the Vunio Home ecosystem showcase
class _ModuleCardData {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;

  const _ModuleCardData({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
  });
}

/// Impact statistic for the numbers section
class _ImpactStat {
  final String value;
  final String label;
  final IconData icon;
  final Color color;

  const _ImpactStat({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
  });
}

/// Marketplace listing preview data
class _MarketplacePreviewItem {
  final String title;
  final String price;
  final String location;
  final IconData icon;

  const _MarketplacePreviewItem({
    required this.title,
    required this.price,
    required this.location,
    required this.icon,
  });
}

/// Testimonial data
class _Testimonial {
  final String quote;
  final String name;
  final String role;
  final String location;
  final Color avatarColor;

  const _Testimonial({
    required this.quote,
    required this.name,
    required this.role,
    required this.location,
    required this.avatarColor,
  });
}

/// All ecosystem module cards shown on the Vunio Home page.
/// Descriptions are written for a diverse agricultural audience
/// including farmers, traders, financial institutions, logistics
/// providers, cooperatives, exporters, and investors.
const List<_ModuleCardData> _allModuleCards = [
  _ModuleCardData(
    id: 'marketplace',
    title: 'Marketplace',
    description:
        'Buy and sell agricultural products, inputs, and equipment. Connect with buyers, sellers, and traders across the value chain.',
    icon: Icons.store_outlined,
    color: Color(0xFF0891B2),
  ),
  _ModuleCardData(
    id: 'farm_management',
    title: 'Farm Management',
    description:
        'Track crops, livestock, inventory, and operations. Ideal for farmers, agronomists, and farm managers.',
    icon: Icons.agriculture_outlined,
    color: Color(0xFF059669),
  ),
  _ModuleCardData(
    id: 'finance',
    title: 'Finance',
    description:
        'Access loans, insurance, savings, and financial tools for agricultural enterprises. Designed for farmers, cooperatives, and financial institutions.',
    icon: Icons.account_balance_outlined,
    color: Color(0xFF0891B2),
  ),
  _ModuleCardData(
    id: 'trader',
    title: 'Trader',
    description:
        'Manage your trading business, inventory, orders, and marketplace sales. Built for agrovets, traders, and agricultural enterprises.',
    icon: Icons.business_center_outlined,
    color: Color(0xFF7C3AED),
  ),
  _ModuleCardData(
    id: 'logistics',
    title: 'Logistics',
    description:
        'Manage transportation, storage, and supply chain coordination for agricultural goods. Essential for traders, transporters, and warehouse operators.',
    icon: Icons.local_shipping_outlined,
    color: Color(0xFFDC2626),
  ),
  _ModuleCardData(
    id: 'agribusiness',
    title: 'Agribusiness',
    description:
        'Manage business operations, sales, procurement, and enterprise analytics for agricultural businesses of all sizes.',
    icon: Icons.business_outlined,
    color: Color(0xFF7C3AED),
  ),
  _ModuleCardData(
    id: 'market_prices',
    title: 'Market Prices',
    description:
        'Real-time and historical price data for crops, livestock, and inputs. Essential intelligence for traders, farmers, and investors.',
    icon: Icons.trending_up_outlined,
    color: FamhubBrandTokens.orange,
  ),
  _ModuleCardData(
    id: 'knowledge',
    title: 'Knowledge Link',
    description:
        'Access agricultural guides, best practices, market insights, and training materials for every role in the ecosystem.',
    icon: Icons.school_outlined,
    color: Color(0xFF7C3AED),
  ),
  _ModuleCardData(
    id: 'opportunities',
    title: 'Opportunities',
    description:
        'Discover funding, partnership, training, and market opportunities across the agricultural value chain.',
    icon: Icons.rocket_launch_outlined,
    color: Color(0xFF059669),
  ),
  _ModuleCardData(
    id: 'ai_assistant',
    title: 'AI Assistant',
    description:
        'Get intelligent recommendations, market analysis, pest diagnosis, and actionable insights for your agricultural operations.',
    icon: Icons.auto_awesome_outlined,
    color: Color(0xFF7C3AED),
  ),
  _ModuleCardData(
    id: 'agri_connect',
    title: 'AgriConnect',
    description:
        'Join communities and connect with farmers, traders, agronomists, buyers, cooperatives, processors, exporters, and service providers across the ecosystem.',
    icon: Icons.hub_outlined,
    color: Color(0xFFDC2626),
  ),
  _ModuleCardData(
    id: 'analytics',
    title: 'Analytics',
    description:
        'Comprehensive data analysis, reporting, and business intelligence for informed decision-making at every level.',
    icon: Icons.analytics_outlined,
    color: Color(0xFF059669),
  ),
  _ModuleCardData(
    id: 'weather',
    title: 'Weather',
    description:
        'Local forecasts, historical climate data, and agricultural alerts to support planning across all operations.',
    icon: Icons.wb_sunny_outlined,
    color: FamhubBrandTokens.orange,
  ),
  _ModuleCardData(
    id: 'traceability',
    title: 'Traceability',
    description:
        'Track products from farm to table with verifiable records and certification. Build trust with buyers, regulators, and export markets.',
    icon: Icons.qr_code_2_outlined,
    color: Color(0xFF0891B2),
  ),
  _ModuleCardData(
    id: 'carbon_credit',
    title: 'Carbon Credit',
    description:
        'Measure, verify, and trade carbon credits from sustainable farming practices. Useful for farmers, cooperatives, and climate-focused investors.',
    icon: Icons.eco_outlined,
    color: Color(0xFF059669),
  ),
  _ModuleCardData(
    id: 'extension_services',
    title: 'Extension Services',
    description:
        'Access advisory support, field guidance, and technical assistance from extension officers and agronomy experts.',
    icon: Icons.support_agent_outlined,
    color: Color(0xFF7C3AED),
  ),
  _ModuleCardData(
    id: 'agri_tech_lab',
    title: 'AgriTech Lab',
    description:
        'Explore and pilot agricultural technology innovations, tools, and experiments for modern farming operations.',
    icon: Icons.science_outlined,
    color: Color(0xFF0891B2),
  ),
  _ModuleCardData(
    id: 'referral_hub',
    title: 'Referral Hub',
    description:
        'Invite others to the ecosystem and track referrals and rewards from your network.',
    icon: Icons.card_giftcard_outlined,
    color: FamhubBrandTokens.orange,
  ),
  _ModuleCardData(
    id: 'reports',
    title: 'Reports & Insights',
    description:
        'Generate detailed reports on production, sales, market trends, and operational performance.',
    icon: Icons.assessment_outlined,
    color: Color(0xFFDC2626),
  ),
];

/// Impact statistics shown in the numbers section
const List<_ImpactStat> _impactStats = [
  _ImpactStat(
    value: '11,542+',
    label: 'Farmers',
    icon: Icons.people_alt_outlined,
    color: Color(0xFF059669),
  ),
  _ImpactStat(
    value: '120+',
    label: 'Markets',
    icon: Icons.store_mall_directory_outlined,
    color: Color(0xFF0891B2),
  ),
  _ImpactStat(
    value: '2.5M+',
    label: 'Transactions',
    icon: Icons.account_balance_outlined,
    color: Color.fromARGB(255, 145, 95, 231),
  ),
  _ImpactStat(
    value: '47',
    label: 'Counties',
    icon: Icons.location_on_outlined,
    color: FamhubBrandTokens.orange,
  ),
];

/// Marketplace listings preview
const List<_MarketplacePreviewItem> _marketplacePreviews = [
  _MarketplacePreviewItem(
    title: 'Fresh Maize',
    price: 'Ksh.3,500/bag',
    location: 'Nakuru',
    icon: Icons.eco_outlined,
  ),
  _MarketplacePreviewItem(
    title: 'Organic Tomatoes',
    price: 'Ksh.1,500/crate',
    location: 'Kisumu',
    icon: Icons.spa_outlined,
  ),
  _MarketplacePreviewItem(
    title: 'Watermelon',
    price: 'Ksh.100/unit',
    location: 'Machakos',
    icon: Icons.water_drop_outlined,
  ),
];

/// Success stories / testimonials
const List<_Testimonial> _testimonials = [
  _Testimonial(
    quote:
        'Vunio transformed how I sell my produce. I now reach buyers across three Counties without leaving my farm.',
    name: 'Henry Ochieng',
    role: 'Tomatoes Farmer',
    location: 'Kisumu county',
    avatarColor: Color(0xFF059669),
  ),
  _Testimonial(
    quote:
        'The financing services helped me secure a loan to expand my poultry business. The process was seamless.',
    name: 'Amina Yusuf',
    role: 'Poultry Farmer',
    location: 'Kwale County',
    avatarColor: Color(0xFF7C3AED),
  ),
  _Testimonial(
    quote:
        'As a trader, the real-time market prices and logistics tracking have been game-changers for my business.',
    name: 'Edith Kanini',
    role: 'Agricultural Trader',
    location: 'Machakos County',
    avatarColor: Color(0xFF0891B2),
  ),
  _Testimonial(
    quote:
        'Our cooperative reduced post-harvest losses by 40% using Vunio\'s storage and logistics coordination.',
    name: 'Grace Mwangi',
    role: 'Cooperative Leader',
    location: 'Nakuru, Kenya',
    avatarColor: FamhubBrandTokens.orange,
  ),
];

class FamhubHomePage extends ConsumerWidget {
  /// Optional callback for the exploration banner's "Sign In" button.
  /// When set, the banner's button uses this instead of the default session gate flow.
  final VoidCallback? onExploreSignIn;

  /// True when rendered inside UnifiedAppShellV2 (e.g. the /home route).
  /// The shell owns the Scaffold/chrome — the page renders body content only.
  final bool inShell;

  const FamhubHomePage({super.key, this.onExploreSignIn, this.inShell = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final size = MediaQuery.of(context).size;
    final isMobile = size.width < 600;
    final isTablet = size.width >= 600 && size.width < 900;

    final body = Column(
      children: [
        // ── Exploration Banner (only for unauthenticated) ──
        if (!isAuthenticated)
          _ExplorationBanner(
            onSignIn:
                onExploreSignIn ??
                () {
                  // Default: handled by session gate
                },
          ),

        // ── Scrollable Content ──
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                // ════════════════════════════════════════════
                // SECTION 1: SPLIT-SCREEN HERO CAROUSEL
                // Auth CTAs (Get Started / Explore as Guest) hidden for
                // authenticated users; the carousel always displays.
                // ════════════════════════════════════════════
                _buildHeroSection(
                  context,
                  theme,
                  colorScheme,
                  isMobile,
                  isAuthenticated,
                ),

                // ════════════════════════════════════════════
                // WEATHER BAND (authenticated only)
                // Compact current-conditions summary; tapping opens
                // the dedicated Weather page.
                // ════════════════════════════════════════════
                if (isAuthenticated)
                  _buildWeatherSection(context, ref, theme, isMobile),

                // ════════════════════════════════════════════
                // SECTION 2: IMPACT NUMBERS (Count-up style)
                // ════════════════════════════════════════════
                _buildImpactSection(
                  theme,
                  colorScheme,
                  isMobile,
                  isTablet,
                  size,
                ),

                // ════════════════════════════════════════════
                // SECTION 3: Vunio MODULES (2 vertical + scrollable)
                // ════════════════════════════════════════════
                _buildFamhubModulesSection(
                  context,
                  ref,
                  theme,
                  colorScheme,
                  isMobile,
                  isTablet,
                  size,
                ),

                // ════════════════════════════════════════════
                // SECTION 4: MARKETPLACE LISTINGS PREVIEW
                // ════════════════════════════════════════════
                _buildMarketplacePreview(context, ref, colorScheme, isMobile),

                // ════════════════════════════════════════════
                // SECTION 5: WHY CHOOSE Vunio
                // ════════════════════════════════════════════
                _buildWhyChooseSection(
                  theme,
                  colorScheme,
                  isMobile,
                  isTablet,
                  size,
                ),

                // ════════════════════════════════════════════
                // SECTION 6: SUCCESS STORIES / TESTIMONIALS
                // ════════════════════════════════════════════
                _buildTestimonialSection(context, theme, colorScheme, isMobile),

                // ════════════════════════════════════════════
                // SECTION 7: FINAL CTA
                // (guest-only — Create Your Free Account)
                // ════════════════════════════════════════════
                if (!isAuthenticated)
                  _buildFinalCtaSection(theme, colorScheme, isMobile),

                // ════════════════════════════════════════════
                // SECTION 8: FOOTER
                // ════════════════════════════════════════════
                _buildFooterSection(
                  theme,
                  colorScheme,
                  isMobile,
                  isTablet,
                  size,
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (inShell) {
      // Rendered inside UnifiedAppShellV2 — the shell owns the Scaffold
      // and SafeArea; no nested top-level chrome.
      return body;
    }
    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(child: body),
    );
  }

  /// ── WEATHER BAND (authenticated only) ──
  ///
  /// Compact current conditions for the signed-in user's best canonical
  /// location. Renders nothing while the session/profile is still
  /// resolving or when no location can be derived.
  Widget _buildWeatherSection(
    BuildContext context,
    WidgetRef ref,
    ThemeData theme,
    bool isMobile,
  ) {
    if (ref.watch(weatherLocationResolvingProvider)) {
      return const SizedBox.shrink();
    }

    final candidate = ref.watch(weatherLocationProvider);
    if (candidate == null) return const SizedBox.shrink();

    final label = ref.watch(weatherLocationLabelProvider);
    final horizontal = isMobile ? 16.0 : 24.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontal, 16, horizontal, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Weather',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => context.go(AppRoutes.weather),
                child: const Text('View all'),
              ),
            ],
          ),
          WeatherCard(
            target: candidate.target,
            locationLabel: label,
            onTap: () => context.go(AppRoutes.weather),
          ),
        ],
      ),
    );
  }

  /// ── SECTION 2: IMPACT NUMBERS ──
  Widget _buildImpactSection(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isMobile,
    bool isTablet,
    Size size,
  ) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        vertical: 10,
        horizontal: isMobile ? 12 : 24,
      ),
      color: colorScheme.background,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (int i = 0; i < _impactStats.length; i++) ...[
            if (i > 0)
              SizedBox(
                height: 32,
                child: VerticalDivider(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                  thickness: 1,
                  width: 12,
                ),
              ),
            Expanded(child: _buildImpactItem(colorScheme, _impactStats[i])),
          ],
        ],
      ),
    );
  }

  Widget _buildImpactItem(ColorScheme colorScheme, _ImpactStat stat) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(stat.icon, size: 18, color: stat.color),
        const SizedBox(height: 4),
        Text(
          stat.value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: stat.color,
          ),
        ),
        Text(
          stat.label,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10.5,
            height: 1.15,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  /// ── SECTION 3: Vunio MODULES ──
  /// First two modules are displayed vertically (stacked).
  /// The rest are shown in a horizontally scrollable row with compact cards.
  Widget _buildFamhubModulesSection(
    BuildContext context,
    WidgetRef ref,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isMobile,
    bool isTablet,
    Size size,
  ) {
    // First two modules (featured) — displayed prominently
    final featuredModules = _allModuleCards.take(2).toList();

    // Remaining modules — shown in horizontal scroll. The most requested
    // services lead the row, followed by the rest in their existing order.
    const moreServicesPriority = <String>[
      'finance',
      'trader',
      'agri_connect',
      'logistics',
      'agri_tech_lab',
      'weather',
    ];
    final priorityIds = moreServicesPriority.toSet();
    final scrollModules = <_ModuleCardData>[
      for (final id in moreServicesPriority)
        _allModuleCards.firstWhere((card) => card.id == id),
      ..._allModuleCards
          .skip(2)
          .where((card) => !priorityIds.contains(card.id)),
    ];

    // On mobile, if there are few modules, just show a grid
    final cardWidth = isMobile
        ? size.width * 0.78
        : isTablet
        ? 280.0
        : 240.0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        isMobile ? 16 : 24,
        isMobile ? 24 : 40,
        isMobile ? 16 : 24,
        isMobile ? 24 : 40,
      ),
      decoration: BoxDecoration(
        color: colorScheme.background,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header
          Text(
            'Explore the Ecosystem',
            style: TextStyle(
              fontSize: isMobile ? 20 : 28,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Everything you need to thrive in agriculture',
            style: TextStyle(
              fontSize: isMobile ? 13 : 15,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: isMobile ? 20 : 28),

          // ── Featured modules (first 2) — vertical stack ──
          ...featuredModules.map(
            (card) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ModuleCardWidget(
                card: card,
                colorScheme: colorScheme,
                theme: theme,
                onTap: () => _openModule(context, card, ref),
              ),
            ),
          ),

          SizedBox(height: isMobile ? 16 : 20),

          // ── Section label for scrollable modules ──
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'More Services',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),

          // ── Scrollable horizontal row ──
          SizedBox(
            height: 132,
            child: _HorizontalScrollArea(
              showArrows: !isMobile,
              builder: (controller) => ListView.separated(
                controller: controller,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.zero,
                itemCount: scrollModules.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final card = scrollModules[index];
                  return SizedBox(
                    width: cardWidth,
                    child: _CompactModuleCard(
                      card: card,
                      colorScheme: colorScheme,
                      theme: theme,
                      onTap: () => _openModule(context, card, ref),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// ── SECTION 4: MARKETPLACE LISTINGS PREVIEW ──
  Widget _buildMarketplacePreview(
    BuildContext context,
    WidgetRef ref,
    ColorScheme colorScheme,
    bool isMobile,
  ) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        isMobile ? 16 : 24,
        isMobile ? 24 : 40,
        isMobile ? 16 : 24,
        isMobile ? 24 : 40,
      ),
      decoration: BoxDecoration(
        color: colorScheme.background,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header with action
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Marketplace Listings',
                      style: TextStyle(
                        fontSize: isMobile ? 20 : 28,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Fresh produce, verified sellers, fair prices',
                      style: TextStyle(
                        fontSize: isMobile ? 13 : 15,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _openModule(
                  context,
                  _allModuleCards.firstWhere((c) => c.id == 'marketplace'),
                  ref,
                ),
                style: TextButton.styleFrom(
                  foregroundColor: colorScheme.primary,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View All',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward_rounded, size: 16),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: isMobile ? 16 : 24),

          // Preview cards
          _HorizontalScrollArea(
            showArrows: !isMobile,
            builder: (controller) => SingleChildScrollView(
              controller: controller,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int i = 0; i < _marketplacePreviews.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    _MarketplacePreviewCard(
                      item: _marketplacePreviews[i],
                      colorScheme: colorScheme,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// ── SECTION 5: WHY CHOOSE Vunio ──
  Widget _buildWhyChooseSection(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isMobile,
    bool isTablet,
    Size size,
  ) {
    const items = <_WhyChooseItem>[
      _WhyChooseItem(
        icon: Icons.verified_outlined,
        title: 'Trusted & Verified',
        description:
            'Every user, product, and transaction is verified for your peace of mind.',
        color: Color(0xFF059669),
      ),
      _WhyChooseItem(
        icon: Icons.phone_iphone_outlined,
        title: 'Works Offline-First',
        description:
            'Access critical features even without internet. Syncs when you reconnect.',
        color: Color(0xFF0891B2),
      ),
      _WhyChooseItem(
        icon: Icons.language_outlined,
        title: 'Multi-Lingual',
        description:
            'Available in English, French, Swahili, and more local languages.',
        color: Color(0xFF7C3AED),
      ),
      _WhyChooseItem(
        icon: Icons.people_outline,
        title: 'For Everyone',
        description:
            'Designed for farmers, traders, cooperatives, and agribusinesses of all sizes.',
        color: FamhubBrandTokens.orange,
      ),
      _WhyChooseItem(
        icon: Icons.security_outlined,
        title: 'Secure Transactions',
        description:
            'End-to-end encrypted payments, contracts, and data protection.',
        color: Color(0xFFDC2626),
      ),
      _WhyChooseItem(
        icon: Icons.support_outlined,
        title: '24/7 Support',
        description:
            'Dedicated support team available in multiple languages via chat and phone.',
        color: Color(0xFF059669),
      ),
    ];

    final crossAxisCount = isMobile ? 1 : (isTablet ? 2 : 3);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        isMobile ? 16 : 24,
        isMobile ? 32 : 48,
        isMobile ? 16 : 24,
        isMobile ? 32 : 48,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Column(
        children: [
          Text(
            'Why Choose Vunio?',
            style: TextStyle(
              fontSize: isMobile ? 20 : 28,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Built for the African agricultural ecosystem',
            style: TextStyle(
              fontSize: isMobile ? 13 : 15,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: isMobile ? 20 : 28),

          // Grid
          ...List.generate((items.length / crossAxisCount).ceil(), (rowIndex) {
            final start = rowIndex * crossAxisCount;
            final end = (start + crossAxisCount).clamp(0, items.length);
            final rowItems = items.sublist(start, end);

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: rowItems
                    .map(
                      (item) => Expanded(
                        child: _WhyChooseCard(
                          item: item,
                          colorScheme: colorScheme,
                          theme: theme,
                        ),
                      ),
                    )
                    .toList(),
              ),
            );
          }),
        ],
      ),
    );
  }

  /// ── SECTION 6: SUCCESS STORIES / TESTIMONIALS ──
  Widget _buildTestimonialSection(
    BuildContext context,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isMobile,
  ) {
    final size = MediaQuery.of(context).size;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        isMobile ? 16 : 24,
        isMobile ? 32 : 48,
        isMobile ? 16 : 24,
        isMobile ? 32 : 48,
      ),
      decoration: BoxDecoration(
        color: colorScheme.background,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Column(
        children: [
          Text(
            'Success Stories',
            style: TextStyle(
              fontSize: isMobile ? 20 : 28,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Hear from our community members',
            style: TextStyle(
              fontSize: isMobile ? 13 : 15,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: isMobile ? 20 : 28),

          // Testimonial cards
          SizedBox(
            height: isMobile ? 280 : 240,
            child: _HorizontalScrollArea(
              showArrows: !isMobile,
              builder: (controller) => ListView.separated(
                controller: controller,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.zero,
                itemCount: _testimonials.length,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (context, index) {
                  final testimonial = _testimonials[index];
                  return SizedBox(
                    width: isMobile ? size.width * 0.8 : 380,
                    child: _TestimonialCard(
                      testimonial: testimonial,
                      colorScheme: colorScheme,
                      theme: theme,
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// ── SECTION 7: FINAL CALL-TO-ACTION ──
  Widget _buildFinalCtaSection(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isMobile,
  ) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        isMobile ? 16 : 24,
        isMobile ? 40 : 64,
        isMobile ? 16 : 24,
        isMobile ? 40 : 64,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primary,
            colorScheme.primary.withValues(alpha: 0.85),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.rocket_launch_rounded,
            size: 48,
            color: colorScheme.onPrimary,
          ),
          SizedBox(height: isMobile ? 16 : 20),
          Text(
            'Ready to Transform Your\nAgricultural Journey?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: isMobile ? 22 : 32,
              fontWeight: FontWeight.w700,
              color: colorScheme.onPrimary,
              height: 1.2,
            ),
          ),
          SizedBox(height: isMobile ? 12 : 16),
          Text(
            'Join thousands of farmers, traders, and agribusinesses\nalready growing with Vunio.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: isMobile ? 14 : 16,
              color: colorScheme.onPrimary.withValues(alpha: 0.9),
              height: 1.4,
            ),
          ),
          SizedBox(height: isMobile ? 24 : 32),
          ElevatedButton.icon(
            onPressed: onExploreSignIn,
            icon: const Icon(Icons.person_add_outlined, size: 20),
            label: Text(
              'Create Your Free Account',
              style: TextStyle(
                fontSize: isMobile ? 15 : 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: colorScheme.primary,
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 28 : 36,
                vertical: 16,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 4,
            ),
          ),
          SizedBox(height: isMobile ? 12 : 16),
          TextButton(
            onPressed: () {
              // Scroll back to explore modules
            },
            style: TextButton.styleFrom(
              foregroundColor: colorScheme.onPrimary.withValues(alpha: 0.85),
            ),
            child: const Text(
              'Explore first — no account needed',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  /// ── SECTION 8: FOOTER ──
  Widget _buildFooterSection(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isMobile,
    bool isTablet,
    Size size,
  ) {
    final columns = isMobile ? 1 : (isTablet ? 2 : 4);
    const footerLinks = <_FooterLinkGroup>[
      _FooterLinkGroup(
        title: 'Platform',
        links: [
          'Marketplace',
          'Farm Management',
          'Finance',
          'Logistics',
          'Knowledge',
        ],
      ),
      _FooterLinkGroup(
        title: 'Company',
        links: ['About Us', 'Careers', 'Blog', 'Press Kit', 'Contact'],
      ),
      _FooterLinkGroup(
        title: 'Support',
        links: [
          'Help Center',
          'FAQs',
          'Community Forum',
          'Report Issue',
          'Status',
        ],
      ),
      _FooterLinkGroup(
        title: 'Legal',
        links: [
          'Privacy Policy',
          'Terms of Service',
          'Cookie Policy',
          'Data Processing',
          'Licenses',
        ],
      ),
    ];

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        isMobile ? 16 : 24,
        isMobile ? 32 : 48,
        isMobile ? 16 : 24,
        isMobile ? 16 : 24,
      ),
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Brand
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.agriculture_rounded,
                  color: colorScheme.onPrimary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Vunio',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.primary,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'vunio.co.ke',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'info@vunio.co.ke  ·  support@vunio.co.ke',
            style: TextStyle(
              fontSize: 11,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: isMobile ? 20 : 24),

          // Link columns
          ...List.generate((footerLinks.length / columns).ceil(), (rowIndex) {
            final start = rowIndex * columns;
            final end = (start + columns).clamp(0, footerLinks.length);
            final rowLinks = footerLinks.sublist(start, end);

            return Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: rowLinks
                    .map(
                      (group) => Expanded(
                        child: _FooterLinkGroupWidget(
                          group: group,
                          colorScheme: colorScheme,
                          theme: theme,
                        ),
                      ),
                    )
                    .toList(),
              ),
            );
          }),

          // Divider
          Divider(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
          SizedBox(height: isMobile ? 12 : 16),

          // Bottom bar
          Row(
            children: [
              Expanded(
                child: Text(
                  '© 2025 Vunio. All rights reserved.',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
              ),
              Row(
                children: [
                  _SocialIcon(icon: Icons.facebook_outlined, onTap: () {}),
                  const SizedBox(width: 8),
                  _SocialIcon(
                    icon: Icons.alternate_email_outlined,
                    onTap: () {},
                  ),
                  const SizedBox(width: 8),
                  _SocialIcon(icon: Icons.videocam_outlined, onTap: () {}),
                ],
              ),
            ],
          ),

          SizedBox(height: isMobile ? 16 : 24),
        ],
      ),
    );
  }

  /// ── PREMIUM SPLIT-SCREEN HERO ──
  /// Uses SplitScreenHero which always renders as a horizontal
  /// 30/70 split — adapts font sizes and spacing on narrow screens.
  Widget _buildHeroSection(
    BuildContext context,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isMobile,
    bool isAuthenticated,
  ) {
    // Compact hero carousel height - fixed for better visual balance
    const heroHeight = 200.0;

    return SizedBox(
      width: double.infinity,
      height: heroHeight,
      child: ClipRRect(
        borderRadius: isMobile
            ? const BorderRadius.vertical(bottom: Radius.circular(24))
            : BorderRadius.zero,
        child: SplitScreenHero(
          // Auth CTAs are hidden for authenticated users; the hero
          // carousel itself still displays for everyone.
          onGetStarted: isAuthenticated
              ? null
              : () {
                  // "Get Started" triggers sign in via the exploration banner's callback
                  onExploreSignIn?.call();
                },
          onExploreAsGuest: isAuthenticated
              ? null
              : () {
                  // Already exploring — no action needed
                },
        ),
      ),
    );
  }

  /// Navigate to the appropriate module page.
  /// Visitors open the real modules — only the data source differs.
  Future<void> _openModule(
    BuildContext context,
    _ModuleCardData card,
    WidgetRef ref,
  ) async {
    switch (card.id) {
      case 'farm_management':
        // Keep anonymous visitors out of the authenticated page lifecycle.
        // The standalone workspace is local sample data and needs no account
        // providers, router history restoration, or farm bootstrap.
        _pushModule(
          context,
          'Farm Management',
          ref.read(isAuthenticatedProvider)
              ? const FarmManagementPage()
              : const GuestFarmManagementWorkspace(),
        );
        break;

      case 'marketplace':
        _pushModule(context, 'Marketplace', const MarketplacePage());
        break;

      case 'knowledge':
        _pushModule(context, 'Knowledge Link', const KnowledgeLinkPage());
        break;

      case 'finance':
        _pushModule(context, 'Finance', const FinancingPage());
        break;

      case 'trader':
        await _openTraderWorkspace(context, ref);
        break;

      case 'logistics':
        _pushModule(context, 'Logistics', const LogisticsPage());
        break;

      case 'ai_assistant':
        // The advisor owns its own Scaffold/AppBar (same as the shell
        // launcher push), so it is pushed without a wrapper.
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                const FarmerAdvisorPage(initialRoute: AppRoutes.aiAssistant),
          ),
        );
        break;

      case 'opportunities':
        _pushModule(context, 'Opportunities', const OpportunitiesPage());
        break;

      case 'agribusiness':
        _pushModule(context, 'Agribusiness', const AgribusinessPage());
        break;

      case 'analytics':
        _pushModule(context, 'Analytics', const AnalyticsPage());
        break;

      case 'market_prices':
        _pushModule(context, 'Market Prices', const MarketPricesPage());
        break;

      case 'agri_connect':
        _pushModule(context, 'AgriConnect', const AgriConnectPage());
        break;

      case 'weather':
        _pushModule(context, 'Weather', const WeatherPage());
        break;

      case 'traceability':
        _pushModule(context, 'Traceability', const TraceabilityPage());
        break;

      case 'carbon_credit':
        _pushModule(context, 'Carbon Credit', const CarbonCreditPage());
        break;

      case 'extension_services':
        _pushModule(
          context,
          'Extension Services',
          const ExtensionServicesPage(),
        );
        break;

      case 'agri_tech_lab':
        _pushModule(context, 'AgriTech Lab', const AgriTechLabPage());
        break;

      case 'referral_hub':
        _pushModule(context, 'Referral Hub', const ReferralHubPage());
        break;

      case 'reports':
        _pushModule(context, 'Reports & Insights', const ReportsCenterPage());
        break;

      default:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${card.title} — Explore other services while we prepare more.',
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
        break;
    }
  }

  /// Opens the Trader workspace through the canonical context path.
  ///
  /// The HOME page is global, so the active context may belong to another
  /// workspace (e.g. Farmer). Pushing the Trader gate with that context made
  /// it look like the user had no business profile. This activates a Trader
  /// workspace context (same path as the workspace switcher) before opening
  /// the Trader landing.
  Future<void> _openTraderWorkspace(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final session = ref.read(sessionProvider);
    if (session is! AuthenticatedSession) {
      _pushModule(context, 'Trader', const TraderWorkspaceGate());
      return;
    }

    List<Map<String, dynamic>> contexts;
    try {
      contexts =
          await ref.read(authServiceProvider).getAvailableWorkspaceContexts();
    } catch (_) {
      contexts = const [];
    }
    if (!context.mounted) return;

    // The context rows do not carry workspace_key/workspace_name, so resolve
    // the Trader workspace id(s) from the workspace catalog (same source as
    // the workspace switcher), then filter contexts by that id.
    List<WorkspaceCatalogItem> catalog = const [];
    try {
      catalog = await ref.read(workspaceCatalogProvider.future);
    } catch (_) {
      catalog = const [];
    }
    if (!context.mounted) return;

    final traderWorkspaceIds = catalog
        .where((w) =>
            WorkspaceDashboardCatalog.normalizeType(w.name) == 'trader' ||
            (w.category != null &&
                WorkspaceDashboardCatalog.normalizeType(w.category) ==
                    'trader'))
        .map((w) => w.id)
        .toSet();

    final traderContexts = contexts
        .where((c) =>
            traderWorkspaceIds.contains(c['workspace_id']?.toString()))
        .toList();

    if (traderContexts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No Trader workspace is available for this account.'),
        ),
      );
      return;
    }

    final active = ref.read(contextProvider);
    bool hasBusiness(Map<String, dynamic> c) =>
        (c['business_profile_id']?.toString() ?? '').isNotEmpty;
    bool matchesActiveWorkspace(Map<String, dynamic> c) =>
        c['workspace_id']?.toString() == active.activeWorkspaceId;

    // Prefer the active Trader context with a linked business profile, then
    // any Trader context with a business profile, then the active workspace.
    final chosen = traderContexts.firstWhere(
      (c) => matchesActiveWorkspace(c) && hasBusiness(c),
      orElse: () => traderContexts.firstWhere(
        hasBusiness,
        orElse: () => traderContexts.firstWhere(
          matchesActiveWorkspace,
          orElse: () => traderContexts.first,
        ),
      ),
    );

    final workspaceId = chosen['workspace_id']?.toString();
    final entityId = chosen['entity_id']?.toString();
    final roleId = chosen['role_id']?.toString();
    final activeMode = chosen['active_mode']?.toString() ?? '';
    if (workspaceId == null ||
        workspaceId.isEmpty ||
        entityId == null ||
        entityId.isEmpty ||
        roleId == null ||
        roleId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Trader workspace context is incomplete.'),
        ),
      );
      return;
    }

    final applied =
        await ref.read(contextProvider.notifier).activateContextRow(
              workspaceId: workspaceId,
              entityId: entityId,
              roleId: roleId,
              activeMode: activeMode,
              businessProfileId: chosen['business_profile_id']?.toString(),
              commitWorkspaceSelection: true,
            );
    if (!context.mounted) return;

    if (applied == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open the Trader workspace. Please try again.',
          ),
        ),
      );
      return;
    }

    refreshEntityScopedProviders(ref);

    if (inShell) {
      final router = GoRouter.of(context);
      final extra = ref
          .read(workspaceHistoryRestoreCoordinatorProvider)
          .createHistoryExtra(
            router.routerDelegate.currentConfiguration.extra,
            workspaceId: workspaceId,
            context: ref.read(contextProvider),
          );
      context.go(AppRoutes.trader, extra: extra);
    } else {
      _pushModule(context, 'Trader', const TraderWorkspaceGate());
    }
  }

  void _pushModule(BuildContext context, String title, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(title),
            elevation: 0,
          ),
          body: page,
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
/// EXPLORATION BANNER
/// ─────────────────────────────────────────────────────────────
///
/// A subtle banner at the top of Vunio Home for unauthenticated
/// visitors. Informs them they are browsing publicly and offers
/// a sign-in option without being intrusive.
class _ExplorationBanner extends StatelessWidget {
  final VoidCallback? onSignIn;

  const _ExplorationBanner({this.onSignIn});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primary.withValues(alpha: 0.08),
            colorScheme.primary.withValues(alpha: 0.04),
          ],
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.explore_outlined, color: colorScheme.primary, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'You are exploring Vunio — no account needed',
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton(
            onPressed: onSignIn,
            style: TextButton.styleFrom(
              foregroundColor: colorScheme.primary,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Sign In',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// ── Horizontal scroller with desktop mouse arrows ──
///
/// Wraps a horizontal `ListView`/`SingleChildScrollView` and overlays
/// left/right arrows on wide layouts. Arrows are disabled at the edges.
class _HorizontalScrollArea extends StatefulWidget {
  final bool showArrows;
  final Widget Function(ScrollController controller) builder;

  const _HorizontalScrollArea({
    required this.builder,
    this.showArrows = true,
  });

  @override
  State<_HorizontalScrollArea> createState() => _HorizontalScrollAreaState();
}

class _HorizontalScrollAreaState extends State<_HorizontalScrollArea> {
  final ScrollController _controller = ScrollController();
  bool _canScrollLeft = false;
  bool _canScrollRight = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateArrows);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateArrows());
  }

  @override
  void dispose() {
    _controller.removeListener(_updateArrows);
    _controller.dispose();
    super.dispose();
  }

  void _updateArrows() {
    if (!mounted || !_controller.hasClients) return;
    final position = _controller.position;
    final canLeft = position.pixels > position.minScrollExtent + 0.5;
    final canRight = position.pixels < position.maxScrollExtent - 0.5;
    if (canLeft != _canScrollLeft || canRight != _canScrollRight) {
      setState(() {
        _canScrollLeft = canLeft;
        _canScrollRight = canRight;
      });
    }
  }

  void _scrollBy(double direction) {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final delta =
        position.viewportDimension * 0.8 * direction;
    final target = (position.pixels + delta)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Re-evaluate after layout when the viewport or content size changes.
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateArrows());

    return Stack(
      children: [
        // Reserve gutters for the arrows so they never cover card content
        // (including the first card's title).
        Padding(
          padding: widget.showArrows
              ? const EdgeInsets.symmetric(horizontal: 40)
              : EdgeInsets.zero,
          child: widget.builder(_controller),
        ),
        if (widget.showArrows) ...[
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Center(
              child: _ScrollArrowButton(
                icon: Icons.chevron_left_rounded,
                tooltip: 'Scroll left',
                onPressed: _canScrollLeft ? () => _scrollBy(-1) : null,
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            child: Center(
              child: _ScrollArrowButton(
                icon: Icons.chevron_right_rounded,
                tooltip: 'Scroll right',
                onPressed: _canScrollRight ? () => _scrollBy(1) : null,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ScrollArrowButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _ScrollArrowButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surface.withValues(alpha: 0.92),
      elevation: 3,
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, size: 20),
        color: colorScheme.onSurface,
        disabledColor: colorScheme.onSurface.withValues(alpha: 0.25),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
/// MODULE CARD WIDGET (Full-width)
/// ─────────────────────────────────────────────────────────────
class _ModuleCardWidget extends StatelessWidget {
  final _ModuleCardData card;
  final ColorScheme colorScheme;
  final ThemeData theme;
  final VoidCallback onTap;

  const _ModuleCardWidget({
    required this.card,
    required this.colorScheme,
    required this.theme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Row(
            children: [
              // ── Icon Container ──
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: card.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(card.icon, size: 26, color: card.color),
              ),
              const SizedBox(width: 16),

              // ── Text Content ──
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      card.description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Arrow Icon ──
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
/// COMPACT MODULE CARD (Horizontal scroll variant)
/// ─────────────────────────────────────────────────────────────
class _CompactModuleCard extends StatelessWidget {
  final _ModuleCardData card;
  final ColorScheme colorScheme;
  final ThemeData theme;
  final VoidCallback onTap;

  const _CompactModuleCard({
    required this.card,
    required this.colorScheme,
    required this.theme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: card.color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(card.icon, size: 18, color: card.color),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                card.title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                card.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
/// MARKETPLACE PREVIEW CARD
/// ─────────────────────────────────────────────────────────────
class _MarketplacePreviewCard extends StatelessWidget {
  final _MarketplacePreviewItem item;
  final ColorScheme colorScheme;

  const _MarketplacePreviewCard({
    required this.item,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8.0,
            offset: const Offset(0, 4),
            spreadRadius: -1.0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Product image / fallback icon
          Container(
            height: 110,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHigh,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16.0),
              ),
            ),
            child: Icon(item.icon, color: colorScheme.primary, size: 32),
          ),
          // Product details
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.price,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 2),
                    Flexible(
                      child: Text(
                        item.location.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
/// WHY CHOOSE ITEM DATA
/// ─────────────────────────────────────────────────────────────
class _WhyChooseItem {
  final IconData icon;
  final String title;
  final String description;
  final Color color;

  const _WhyChooseItem({
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
  });
}

/// ─────────────────────────────────────────────────────────────
/// WHY CHOOSE CARD
/// ─────────────────────────────────────────────────────────────
class _WhyChooseCard extends StatelessWidget {
  final _WhyChooseItem item;
  final ColorScheme colorScheme;
  final ThemeData theme;

  const _WhyChooseCard({
    required this.item,
    required this.colorScheme,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: item.color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(item.icon, size: 22, color: item.color),
          ),
          const SizedBox(height: 12),
          Text(
            item.title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.description,
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
/// TESTIMONIAL CARD
/// ─────────────────────────────────────────────────────────────
class _TestimonialCard extends StatelessWidget {
  final _Testimonial testimonial;
  final ColorScheme colorScheme;
  final ThemeData theme;

  const _TestimonialCard({
    required this.testimonial,
    required this.colorScheme,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Quote mark
          Icon(
            Icons.format_quote_rounded,
            size: 36,
            color: testimonial.avatarColor.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 4),
          // Quote text
          Expanded(
            child: Text(
              testimonial.quote,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: colorScheme.onSurface,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Author info
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: testimonial.avatarColor.withValues(alpha: 0.2),
                child: Text(
                  testimonial.name.isNotEmpty ? testimonial.name[0] : '?',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: testimonial.avatarColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      testimonial.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      '${testimonial.role} · ${testimonial.location}',
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
/// FOOTER LINK GROUP
/// ─────────────────────────────────────────────────────────────
class _FooterLinkGroup {
  final String title;
  final List<String> links;

  const _FooterLinkGroup({required this.title, required this.links});
}

/// ─────────────────────────────────────────────────────────────
/// FOOTER LINK GROUP WIDGET
/// ─────────────────────────────────────────────────────────────
class _FooterLinkGroupWidget extends StatelessWidget {
  final _FooterLinkGroup group;
  final ColorScheme colorScheme;
  final ThemeData theme;

  const _FooterLinkGroupWidget({
    required this.group,
    required this.colorScheme,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          group.title,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        ...group.links.map(
          (link) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: InkWell(
              onTap: () {},
              child: Text(
                link,
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// ─────────────────────────────────────────────────────────────
/// SOCIAL ICON
/// ─────────────────────────────────────────────────────────────
class _SocialIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _SocialIcon({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Icon(
          icon,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
