import 'package:flutter/material.dart';
import '../ambiance/ambiance.dart';

class AppColors {
  AppColors._();

  // Dark theme colors
  static const background = Color(0xFF0D0D0D);
  static const surface = Color(0xFF1A1A1A);
  static const surfaceVariant = Color(0xFF262626);
  static const accent = Color(0xFFF6C945);
  // The same yellow, darkened for text and icons on the light theme: the
  // bright yellow is fine as a fill but reads at ~1.6:1 on white.
  static const accentInk = Color(0xFF7A5600);
  static const textPrimary = Colors.white;
  static const textSecondary = Color(0xFF9E9E9E);

  // Light theme colors
  static const lightBackground = Color(0xFFFAFAFA);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceVariant = Color(0xFFF5F5F5);
  static const lightTextPrimary = Colors.black;
  static const lightTextSecondary = Color(0xFF666666);
}

/// Progress colour for a fully-watched show. A cancelled series is a dead
/// end rather than an achievement, so it reads as inactive instead of
/// sharing the "you finished it" purple.
Color watchedSeriesColor({required bool isCancelled}) =>
    isCancelled ? Colors.blueGrey : Colors.purple;

/// AppColors' fields are fixed dark-mode values by themselves — widgets that
/// referenced them directly stayed dark even when the user picked light
/// theme. These getters resolve the right variant from the active [Theme],
/// the same way [buildAppTheme] already does for Material's own widgets
/// (AppBar, Chip, etc).
extension AppColorsContext on BuildContext {
  bool get _isDarkMode => Theme.of(this).brightness == Brightness.dark;
  Color get colorBackground => _isDarkMode ? AppColors.background : AppColors.lightBackground;
  Color get colorSurface => _isDarkMode ? AppColors.surface : AppColors.lightSurface;
  Color get colorSurfaceVariant => _isDarkMode ? AppColors.surfaceVariant : AppColors.lightSurfaceVariant;
  Color get colorTextPrimary => _isDarkMode ? AppColors.textPrimary : AppColors.lightTextPrimary;
  Color get colorTextSecondary => _isDarkMode ? AppColors.textSecondary : AppColors.lightTextSecondary;

  /// The accent for fills: buttons, progress bars, badges. The app's yellow,
  /// or the current ambiance's colour.
  Color get colorAccent => ambiance.accent;

  /// The accent for text and icons drawn on the page background (links,
  /// selected labels, small highlights). Fills keep [colorAccent].
  Color get colorAccentText => _isDarkMode ? ambiance.accent : ambiance.ink;

  /// "Today / tomorrow" highlight (orange) and "in a few weeks" (blue), with
  /// light-theme shades that stay readable on white.
  Color get colorSoon => _isDarkMode ? Colors.orange : const Color(0xFFB35200);
  Color get colorLater => _isDarkMode ? const Color(0xFF64B5F6) : const Color(0xFF1565C0);
}

ThemeData buildAppTheme({bool isDark = true, Ambiance ambiance = Ambiance.none}) {
  final accent = ambiance.accent;
  final bg = isDark ? AppColors.background : AppColors.lightBackground;
  final surface = isDark ? AppColors.surface : AppColors.lightSurface;
  final surfaceVariant = isDark ? AppColors.surfaceVariant : AppColors.lightSurfaceVariant;
  final textPrimary = isDark ? AppColors.textPrimary : AppColors.lightTextPrimary;
  final textSecondary = isDark ? AppColors.textSecondary : AppColors.lightTextSecondary;
  final dividerColor = isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE0E0E0);
  final accentText = isDark ? accent : ambiance.ink;

  final base = ThemeData(
    useMaterial3: true,
    brightness: isDark ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: accent,
      surface: surface,
    ),
    scaffoldBackgroundColor: bg,
    fontFamily: 'Inter',
    extensions: [AmbianceTheme(ambiance)],
  );

  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: textPrimary,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Inter',
        color: textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: bg,
      indicatorColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: 'Inter',
          fontSize: 11,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? accentText : textSecondary,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? accentText : textSecondary,
        );
      }),
    ),
    listTileTheme: ListTileThemeData(
      textColor: textPrimary,
      iconColor: textSecondary,
    ),
    dividerTheme: DividerThemeData(
      color: dividerColor,
      thickness: 1,
      space: 1,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: textPrimary,
      unselectedLabelColor: textSecondary,
      indicatorColor: textPrimary,
      labelStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700, fontSize: 13),
      unselectedLabelStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700, fontSize: 13),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accent,
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return accent;
        return Colors.transparent;
      }),
      checkColor: const WidgetStatePropertyAll(Colors.black),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.black,
        textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accentText,
        textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: surfaceVariant,
      selectedColor: accent,
      labelStyle: TextStyle(fontFamily: 'Inter', color: textPrimary, fontWeight: FontWeight.w600),
      secondaryLabelStyle: const TextStyle(fontFamily: 'Inter', color: Colors.black, fontWeight: FontWeight.w700),
      side: BorderSide.none,
    ),
  );
}
