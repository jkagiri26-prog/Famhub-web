/// ============================================================
/// ROUTE NAMES (SINGLE SOURCE OF ROUTE CONSTANTS)
/// ============================================================
///
/// 🧠 ARCHITECTURAL ROLE:
///   core/router/route_names.dart = route constant definitions
///
/// ✅ Rules:
///   - ALL module routes defined here
///   - ALL named routes defined here
///   - System routes defined here
///
/// ❌ Does NOT:
///   - Import registries
///   - Configure GoRouter
///   - Import any UI
/// ============================================================
class AppRoutes {
  // =========================
  // CORE SHELL ENTRY POINTS
  // =========================

  /// Root dashboard (OS home)
  static const root = '/';

  /// Named route key for root
  static const rootName = 'root';

  /// Generic dynamic module route
  static const module = '/module/:id';

  // =========================
  // MODULE ROUTES
  // =========================

  /// Farm module
  static const farm = '/farm';
  static const farmName = 'farm';

  /// Marketplace module
  static const marketplace = '/marketplace';
  static const marketplaceName = 'marketplace';

  /// Buyer order history and detail.
  static const marketplaceOrders = '/marketplace/orders';
  static const marketplaceOrdersName = 'marketplace_orders';
  static const marketplaceOrderDetail = '/marketplace/orders/:orderId';
  static const marketplaceOrderDetailName = 'marketplace_order_detail';

  static String marketplaceOrderDetailLocation(String orderId) =>
      '/marketplace/orders/$orderId';

  /// Analytics module
  static const analytics = '/analytics';
  static const analyticsName = 'analytics';

  /// Finance module
  static const finance = '/finance';
  static const financeName = 'finance';

  /// Finance module — Phase 1 catalogue sub-pages.
  /// Registered by DynamicRouteRegistrar ONLY while the `finance` module is
  /// enabled, so a disabled module exposes no catalogue entry point.
  static const financingCatalog = '/finance/catalogue';
  static const financingCatalogName = 'finance_catalogue';
  static const financingManagement = '/finance/management';
  static const financingManagementName = 'finance_management';

  /// Finance account — read-only obligations, verified payments and
  /// payment-attempt status. Registered only while the `finance` module is
  /// enabled.
  static const financeAccount = '/finance/account';
  static const financeAccountName = 'finance_account';

  /// Finance module — provider detail.
  ///
  /// `:slug` is the canonical public identifier of a partner
  /// (`financing.public_financial_providers.slug`, UNIQUE and CHECK-constrained
  /// to `^[a-z0-9]+(-[a-z0-9]+)*$`). The row id stays the foreign key used by
  /// every query; the slug only addresses the page, so a browser refresh or a
  /// direct deep link resolves to the same screen as an in-app tap.
  static const financingProviderDetail = '/finance/providers/:slug';
  static const financingProviderDetailName = 'finance_provider_detail';

  /// Location builder for [financingProviderDetail]. Keeps the path pattern
  /// and the path values in one file so the two can never drift.
  static String financingProviderLocation(String slug) =>
      '/finance/providers/$slug';

  /// Logistics module
  static const logistics = '/logistics';
  static const logisticsName = 'logistics';

  /// Traceability module
  static const traceability = '/traceability';
  static const traceabilityName = 'traceability';

  /// Carbon credit module
  static const carbonCredit = '/carbon-credit';
  static const carbonCreditName = 'carbonCredit';

  /// Knowledge link module
  static const knowledge = '/knowledge';
  static const knowledgeName = 'knowledge';

  /// Agribusiness module
  static const agribusiness = '/agribusiness';
  static const agribusinessName = 'agribusiness';

  /// Opportunities module
  static const opportunities = '/opportunities';
  static const opportunitiesName = 'opportunities';

  /// Extension services module
  static const extension = '/extension';
  static const extensionName = 'extension';

  /// Agri connect module
  static const connect = '/connect';
  static const connectName = 'agriConnect';

  /// Agri tech lab module
  static const techLab = '/tech-lab';
  static const techLabName = 'agriTechLab';

  /// Referral hub module
  static const referrals = '/referrals';
  static const referralsName = 'referrals';

  /// Public referral invitation link: https://vunio.co.ke/r/CODE
  static const referralLink = '/r/:code';
  static const referralLinkName = 'referral_link';

  static String referralLinkLocation(String code) => '/r/$code';

  /// Profile module
  static const profile = '/profile';
  static const profileName = 'profile';

  /// Universal Subscription Centre (workspace-independent)
  static const subscription = '/subscription';
  static const subscriptionName = 'subscription';

  /// Settings (nested under profile)
  static const settings = '/profile/settings';
  static const settingsName = 'settings';

  /// Admin console module
  static const admin = '/admin';
  static const adminName = 'admin';

  /// Trader workspace module
  static const trader = '/trader';
  static const traderName = 'trader';

  /// Guest page
  static const guest = '/guest';
  static const guestName = 'guest';

  // =========================
  // SYSTEM
  // =========================

  // =========================
  // ENTERPRISE PHASE: SYSTEM PAGES
  // =========================

  /// Home screen
  static const home = '/home';
  static const homeName = 'home';

  /// Global search
  static const search = '/search';
  static const searchName = 'search';

  /// Notification center
  static const notifications = '/notifications';
  static const notificationsName = 'notifications';

  /// Command palette
  static const commandPalette = '/command-palette';
  static const commandPaletteName = 'commandPalette';

  /// Runtime settings
  static const runtimeSettings = '/settings';
  static const runtimeSettingsName = 'runtimeSettings';

  /// Reports center
  static const reports = '/reports';
  static const reportsName = 'reports';

  /// AI assistant
  static const aiAssistant = '/ai-assistant';
  static const aiAssistantName = 'aiAssistant';

  /// Weather (shared platform capability, not a workspace module)
  static const weather = '/weather';
  static const weatherName = 'weather';

  /// 404 fallback
  static const notFound = '/404';
}
