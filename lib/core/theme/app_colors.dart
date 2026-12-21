import 'package:material_ui/material_ui.dart';

/// Unified neutral Material 3 surface & semantic palette tokens.
abstract final class AppColors {
  // Seed accent (Cashew lavender-periwinkle)
  static const Color seedAccent = Color(0xFF9BB0F8);

  // Dark (single unified neutral family)
  static const Color darkSurface = Color(0xFF0E0F12);
  static const Color darkSurfaceLow = Color(0xFF131418);
  static const Color darkSurfaceContainer = Color(0xFF18191D);
  static const Color darkSurfaceHigh = Color(0xFF222328);
  static const Color darkOutline = Color(0xFF2C2D34);

  // High-contrast pastel FAB matching Material 3 / Cashew
  static const Color fabPastelDark = Color(0xFFC8D2EC);
  static const Color fabOnPastelDark = Color(0xFF121318);

  // Light (neutral M3 tones)
  static const Color lightSurface = Color(0xFFF6F7FA);
  static const Color lightSurfaceLow = Color(0xFFFFFFFF);
  static const Color lightSurfaceContainer = Color(0xFFFFFFFF);
  static const Color lightSurfaceHigh = Color(0xFFECEEF3);
  static const Color lightOutline = Color(0xFFDFE2EA);

  // Semantic accents
  static const Color expenseRed = Color(0xFFEF6C6C);
  static const Color expenseRedLight = Color(0xFFD32F2F);
  static const Color incomeGreen = Color(0xFF4ADE80);
  static const Color incomeGreenLight = Color(0xFF15803D);
  static const Color warningAmber = Color(0xFFFBBF24);
  static const Color warningAmberLight = Color(0xFFB45309);
  static const Color cpiPurple = Color(0xFFA78BFA);
  static const Color cpiPurpleLight = Color(0xFF6D28D9);
}

/// Theme-aware semantic colors exposed via `Theme.of(context).extension`.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.cardBackground,
    required this.cardBorder,
    required this.subtleSurface,
    required this.expense,
    required this.income,
    required this.warning,
    required this.cpi,
    required this.mutedText,
  });

  final Color cardBackground;
  final Color cardBorder;
  final Color subtleSurface;
  final Color expense;
  final Color income;
  final Color warning;
  final Color cpi;
  final Color mutedText;

  static const AppSemanticColors dark = AppSemanticColors(
    cardBackground: AppColors.darkSurfaceContainer,
    cardBorder: AppColors.darkOutline,
    subtleSurface: AppColors.darkSurfaceHigh,
    expense: AppColors.expenseRed,
    income: AppColors.incomeGreen,
    warning: AppColors.warningAmber,
    cpi: AppColors.cpiPurple,
    mutedText: Color(0xFF9A9BA5),
  );

  static const AppSemanticColors light = AppSemanticColors(
    cardBackground: AppColors.lightSurfaceContainer,
    cardBorder: AppColors.lightOutline,
    subtleSurface: AppColors.lightSurfaceHigh,
    expense: AppColors.expenseRedLight,
    income: AppColors.incomeGreenLight,
    warning: AppColors.warningAmberLight,
    cpi: AppColors.cpiPurpleLight,
    mutedText: Color(0xFF5B6475),
  );

  @override
  AppSemanticColors copyWith({
    Color? cardBackground,
    Color? cardBorder,
    Color? subtleSurface,
    Color? expense,
    Color? income,
    Color? warning,
    Color? cpi,
    Color? mutedText,
  }) {
    return AppSemanticColors(
      cardBackground: cardBackground ?? this.cardBackground,
      cardBorder: cardBorder ?? this.cardBorder,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      expense: expense ?? this.expense,
      income: income ?? this.income,
      warning: warning ?? this.warning,
      cpi: cpi ?? this.cpi,
      mutedText: mutedText ?? this.mutedText,
    );
  }

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) {
      return this;
    }
    return AppSemanticColors(
      cardBackground:
          Color.lerp(cardBackground, other.cardBackground, t) ?? cardBackground,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t) ?? cardBorder,
      subtleSurface:
          Color.lerp(subtleSurface, other.subtleSurface, t) ?? subtleSurface,
      expense: Color.lerp(expense, other.expense, t) ?? expense,
      income: Color.lerp(income, other.income, t) ?? income,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      cpi: Color.lerp(cpi, other.cpi, t) ?? cpi,
      mutedText: Color.lerp(mutedText, other.mutedText, t) ?? mutedText,
    );
  }
}

/// Convenience getter for semantic colors on [BuildContext].
extension AppSemanticColorsX on BuildContext {
  AppSemanticColors get semanticColors {
    return Theme.of(this).extension<AppSemanticColors>() ??
        (Theme.of(this).brightness == Brightness.dark
            ? AppSemanticColors.dark
            : AppSemanticColors.light);
  }
}
