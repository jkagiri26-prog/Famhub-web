/// ============================================================
/// SHELL THEME PROVIDER — Riverpod state management for ShellTheme
/// ============================================================
///
/// 🎯 PURPOSE:
///   Provides reactive ShellTheme to the entire app.
///   Supports runtime theme switching and brand configuration.
///
/// ✅ Domain-Agnostic:
///   - The shell palette model stays neutral and reusable
///   - Vunio brand colours are injected via [FamhubBrandTokens]
///   - Supports any domain: Vunio, FactoryERP, Social, Healthcare, etc.
///
/// ✅ Usage for any domain:
///   ```dart
///   final shellTheme = ref.watch(shellThemeProvider);
///   final themeMode = ref.watch(themeModeProvider);
///   ```
/// ============================================================
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shell_theme.dart';

/// ============================================================
/// Vunio BRAND TOKENS — Central colour identity
/// ============================================================
///
/// Single source of truth for the Vunio accent. Changing these
/// values re-skins the entire app — no widget hardcodes the brand.
///
/// The previous purple-blue accent (#6366F1) is replaced with a
/// deep natural agriculture green. Dark mode uses a lighter tint
/// of the same hue so text/buttons keep accessible contrast on
/// dark surfaces.
class FamhubBrandTokens {
  const FamhubBrandTokens._();

  /// Primary brand green — deep natural agriculture green.
  static const Color green = Color(0xFF256D3A);

  /// App bar and bottom-navigation chrome.
  static const Color chrome = Color(0xFF256D3A);
  static const Color chromeSelected = Color(0xFF3E9155);
  static const Color onChrome = Color(0xFFFFFFFF);
  static const Color onChromeMuted = Color(0xFFC9DBCE);
  static const Color chromeBorder = Color(0xFF1B5229);

  /// Dark-mode chrome.
  static const Color chromeDark = Color(0xFF1B5229);
  static const Color chromeSelectedDark = Color(0xFF2F7F46);
  static const Color onChromeDark = Color(0xFFFFFFFF);
  static const Color onChromeMutedDark = Color(0xFFA9C4B0);
  static const Color chromeBorderDark = Color(0xFF12301B);

  /// Supporting fresh green for subtle green details.
  static const Color freshGreen = Color(0xFF4CAF50);

  /// Agricultural orange — the secondary brand accent.
  static const Color orange = Color(0xFFF28C28);

  /// Light-mode page background — very light warm green/neutral.
  static const Color greenBackground = Color(0xFFF3F7F0);

  /// Warm neutral/cream surface for warm content areas where appropriate.
  static const Color cream = Color(0xFFFAF8F2);

  /// Content canvas — warm cream from the isolated Vunio direction.
  static const Color creamBackground = Color(0xFFF5F1E8);

  /// Warm secondary surface for inputs, chips and tinted strips.
  static const Color creamSurface = Color(0xFFEDE6DB);

  /// Warm border / divider for cards and content surfaces.
  static const Color creamBorder = Color(0xFFE8E2D6);

  /// Warm hover tint.
  static const Color creamHover = Color(0xFFF0EAE0);

  /// Warm text scale for the cream canvas.
  static const Color textPrimary = Color(0xFF221A14);
  static const Color textSecondary = Color(0xFF6F665C);
  static const Color textTertiary = Color(0xFFA59C90);

  /// Module accents — applied only inside a module's content area.
  /// The shell chrome always stays Vunio green.
  static const Color marketplaceAccent = Color(0xFF954224);
  static const Color farmCropAccent = Color(0xFF4C7A34);
  static const Color farmLivestockAccent = Color(0xFF8A5A2B);
  static const Color connectAccent = Color(0xFF3F6E9E);

  /// Light-mode subtle green surface (inputs, chips, hovers).
  static const Color greenSurface = Color(0xFFEAF2E6);

  /// Light-mode green-tinted border / divider.
  static const Color greenBorder = Color(0xFFD9E4D3);

  /// Light-mode hover tint.
  static const Color greenHover = Color(0xFFEEF4EA);

  /// Light-mode status-bar foreground (green-neutral).
  static const Color statusTextLight = Color(0xFF4B5A4F);

  /// Dark-mode primary — accessible lighter tint of the brand green.
  static const Color greenDark = Color(0xFF7CCB97);

  /// Dark-mode accent — lighter orange for accessible contrast on dark surfaces.
  static const Color orangeDark = Color(0xFFF7A54B);

  /// Dark-mode page background — warm, green-tinted near-black.
  static const Color greenBackgroundDark = Color(0xFF0F1512);

  /// Dark-mode surface.
  static const Color greenSurfaceDark = Color(0xFF1A221C);

  /// Dark-mode surface variant.
  static const Color greenSurfaceVariantDark = Color(0xFF2A342C);

  /// Dark-mode border / divider.
  static const Color greenBorderDark = Color(0xFF334036);

  /// Dark-mode status-bar foreground.
  static const Color statusTextDark = Color(0xFF9DB3A2);
}

/// Provides the application's ShellTheme configuration.
///
/// The shell itself stays domain-agnostic; Vunio injects its brand
/// identity here through the centralized palette tokens above, which
/// flow into [ColorScheme] via [ShellTheme.toThemeData].
final shellThemeProvider = Provider<ShellTheme>((ref) {
  final light = ShellTheme.defaultLight.copyWith(
    name: 'Vunio Light',
    primary: FamhubBrandTokens.green,
    accent: FamhubBrandTokens.orange,
    borderFocused: FamhubBrandTokens.green,
    background: FamhubBrandTokens.creamBackground,
    surfaceVariant: FamhubBrandTokens.creamSurface,
    border: FamhubBrandTokens.creamBorder,
    divider: FamhubBrandTokens.creamBorder,
    hover: FamhubBrandTokens.creamHover,
    primaryText: FamhubBrandTokens.textPrimary,
    secondaryText: FamhubBrandTokens.textSecondary,
    tertiaryText: FamhubBrandTokens.textTertiary,
    navigationBg: const Color(0xFFFFFFFF),
    navigationHover: FamhubBrandTokens.creamHover,
    navigationSelectedBg: FamhubBrandTokens.green.withValues(alpha: 0.08),
    navigationSelectedText: FamhubBrandTokens.green,
    chromeBackground: FamhubBrandTokens.chrome,
    onChrome: FamhubBrandTokens.onChrome,
    onChromeMuted: FamhubBrandTokens.onChromeMuted,
    chromeBorder: FamhubBrandTokens.chromeBorder,
    chromeNavSelectedBg: FamhubBrandTokens.chromeSelected,
    statusBarBg: FamhubBrandTokens.creamBackground,
    statusBarText: FamhubBrandTokens.textSecondary,
  );

  final dark = ShellTheme.defaultDark.copyWith(
    name: 'Vunio Dark',
    primary: FamhubBrandTokens.greenDark,
    accent: FamhubBrandTokens.orangeDark,
    borderFocused: FamhubBrandTokens.greenDark,
    background: FamhubBrandTokens.greenBackgroundDark,
    surface: FamhubBrandTokens.greenSurfaceDark,
    surfaceVariant: FamhubBrandTokens.greenSurfaceVariantDark,
    border: FamhubBrandTokens.greenBorderDark,
    divider: FamhubBrandTokens.greenBorderDark,
    hover: FamhubBrandTokens.greenSurfaceVariantDark,
    tertiaryText: FamhubBrandTokens.statusTextDark,
    navigationBg: FamhubBrandTokens.greenSurfaceDark,
    navigationHover: FamhubBrandTokens.greenSurfaceVariantDark,
    navigationSelectedBg: FamhubBrandTokens.greenDark.withValues(alpha: 0.12),
    navigationSelectedText: FamhubBrandTokens.greenDark,
    chromeBackground: FamhubBrandTokens.chromeDark,
    onChrome: FamhubBrandTokens.onChromeDark,
    onChromeMuted: FamhubBrandTokens.onChromeMutedDark,
    chromeBorder: FamhubBrandTokens.chromeBorderDark,
    chromeNavSelectedBg: FamhubBrandTokens.chromeSelectedDark,
    statusBarBg: FamhubBrandTokens.greenBackgroundDark,
    statusBarText: FamhubBrandTokens.statusTextDark,
  );

  return ShellTheme(
    light: light,
    dark: dark,
    brand: const ShellBrand(
      name: 'Vunio',
      tagline: 'Your Complete Agricultural Platform',
    ),
    assets: const ShellAssets(
      logoAsset: 'assets/images/vunio_logo_appbar.webp',
    ),
  );
});

/// Manages the current ThemeMode (light / dark / system).
/// Defaults to ThemeMode.system so the app follows the OS setting.
///
/// To change the theme mode at runtime:
/// ```dart
/// ref.read(themeModeProvider.notifier).toggle();
/// ref.read(themeModeProvider.notifier).set(ThemeMode.dark);
/// ```
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  void set(ThemeMode mode) => state = mode;

  void toggle() {
    // Toggle between light and dark only (no system mode in manual toggle)
    state = switch (state) {
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.light,
      ThemeMode.system => ThemeMode.dark,
    };
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
