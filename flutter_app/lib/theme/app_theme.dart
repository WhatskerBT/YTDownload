import 'package:material_ui/material_ui.dart';

class AppColors {
  static const topBarBg = Color(0xFF171515);
  static const canvasBg = Color(0xFF211F1F);
  static const inputBg = Color(0xFF242121);
  static const cardBg = Color(0xFF2A2727);
  static const cardHoverBg = Color(0xFF312E2E);
  static const surfaceElevated = Color(0xFF2E2B2B);

  static const borderSubtle = Color(0xFF383434);
  static const borderPill = Color(0xFF4A4646);
  static const borderFocus = Color(0xFF8C8787);

  static const textPrimary = Color(0xFFECECEC);
  static const textSecondary = Color(0xFF9E9A9A);
  static const textMuted = Color(0xFF6B6767);
  static const emptyIcon = Color(0xFFB5B1B1);

  static const progressActive = Color(0xFFE53935);
  static const progressTrack = Color(0xFF3B3737);
  static const accent = Color(0xFFE53935);
  static const accentHover = Color(0xFFEF5350);
  static const accentText = Color(0xFFFFFFFF);
  static const success = Color(0xFF4ADE80);
  static const error = Color(0xFFF87171);
  static const warning = Color(0xFFFBBF24);
}

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.canvasBg,
    colorScheme: const ColorScheme.dark(
      surface: AppColors.cardBg,
      primary: AppColors.textPrimary,
      secondary: AppColors.textSecondary,
      error: AppColors.error,
    ),
    fontFamily: 'Segoe UI',
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.topBarBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      textStyle: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
    ),
  );
}
