import 'package:flutter/material.dart';

/// Vzhled appky.
///
/// Výrazná je jen jedna věc: barva kontejneru, kam odpad patří (výsledek se jí
/// celý vybarví). Všechno ostatní je klidné: světlý „betonový“ podklad, tmavý text
/// a jedna doplňková barva – zelená jako kontejner na sklo.
/// Písmo je systémové (SF na iPhonu, Roboto na Androidu), aby fungovala
/// velikost textu nastavená v telefonu.
class AppColors {
  // světlý režim
  static const concrete = Color(0xFFEEF1EC); // podklad
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF1C2621); // text
  static const inkMuted = Color(0xFF56635C); // vedlejší text (kontrast 5,9:1 na podkladu)
  static const line = Color(0xFFD5DBD4);
  static const glassGreen = Color(0xFF17633F); // doplňková barva (tlačítka, výběr)

  // tmavý režim
  static const asphalt = Color(0xFF141A17);
  static const surfaceDark = Color(0xFF1E2622);
  static const inkDark = Color(0xFFE7ECE8);
  static const inkMutedDark = Color(0xFFA3B0A9);
  static const lineDark = Color(0xFF34403A);
  static const glassGreenDark = Color(0xFF6CCB98);
}

/// Text, který je čitelný na dané barvě (černý na žluté, bílý na červené…).
Color onColor(Color background) =>
    background.computeLuminance() > 0.35 ? const Color(0xFF15130E) : Colors.white;

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: dark ? AppColors.glassGreenDark : AppColors.glassGreen,
    onPrimary: dark ? AppColors.asphalt : Colors.white,
    secondary: dark ? AppColors.glassGreenDark : AppColors.glassGreen,
    onSecondary: dark ? AppColors.asphalt : Colors.white,
    error: dark ? const Color(0xFFFF8A80) : const Color(0xFFB3261E),
    onError: dark ? AppColors.asphalt : Colors.white,
    surface: dark ? AppColors.asphalt : AppColors.concrete,
    onSurface: dark ? AppColors.inkDark : AppColors.ink,
    onSurfaceVariant: dark ? AppColors.inkMutedDark : AppColors.inkMuted,
    surfaceContainerLowest: dark ? AppColors.surfaceDark : AppColors.surface,
    surfaceContainerLow: dark ? AppColors.surfaceDark : AppColors.surface,
    surfaceContainer: dark ? AppColors.surfaceDark : AppColors.surface,
    surfaceContainerHigh: dark ? AppColors.surfaceDark : AppColors.surface,
    outline: dark ? AppColors.lineDark : AppColors.line,
    outlineVariant: dark ? AppColors.lineDark : AppColors.line,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = base.textTheme.apply(
    bodyColor: scheme.onSurface,
    displayColor: scheme.onSurface,
  );

  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text.copyWith(
      // velké titulky: těžké a sevřené
      displaySmall: text.displaySmall?.copyWith(
          fontWeight: FontWeight.w800, letterSpacing: -1.2, height: 1.05),
      headlineLarge: text.headlineLarge?.copyWith(
          fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.1),
      headlineSmall: text.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700, letterSpacing: -0.3),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? AppColors.surfaceDark : AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primary.withValues(alpha: 0.14),
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => text.labelMedium?.copyWith(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
          )),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
          )),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        textStyle: text.labelLarge?.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        textStyle: text.labelLarge?.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: dark ? AppColors.surfaceDark : AppColors.surface,
      side: BorderSide(color: scheme.outline),
      shape: const StadiumBorder(),
      labelStyle: text.labelLarge?.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w600),
    ),
    dividerTheme: DividerThemeData(color: scheme.outline, thickness: 1, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
