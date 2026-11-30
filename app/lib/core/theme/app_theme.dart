import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';

/// Spacing scale (4pt grid). Named steps keep the vertical rhythm consistent.
class Gap {
  const Gap._();
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;
}

class Radii {
  const Radii._();
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 26.0;
  static const pill = 999.0;
}

class FinTheme {
  const FinTheme._();

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final isDark = b == Brightness.dark;

    final bg = isDark ? FinColors.darkBg : FinColors.lightBg;
    final surface = isDark ? FinColors.darkSurface : FinColors.lightSurface;
    final surfaceAlt =
        isDark ? FinColors.darkSurfaceAlt : FinColors.lightSurfaceAlt;
    final border = isDark ? FinColors.darkBorder : FinColors.lightBorder;
    final ink = isDark ? FinColors.darkInk : FinColors.lightInk;
    final inkMuted = isDark ? FinColors.darkInkMuted : FinColors.lightInkMuted;
    final primary = isDark ? FinColors.brandBright : FinColors.brand;

    final scheme = ColorScheme(
      brightness: b,
      primary: primary,
      onPrimary: isDark ? const Color(0xFF042F2A) : Colors.white,
      primaryContainer: isDark ? const Color(0xFF115E59) : FinColors.brandSoft,
      onPrimaryContainer: isDark ? FinColors.brandSoft : const Color(0xFF042F2A),
      secondary: FinColors.accent,
      onSecondary: Colors.white,
      secondaryContainer:
          isDark ? const Color(0xFF312E81) : FinColors.accentSoft,
      onSecondaryContainer:
          isDark ? FinColors.accentSoft : const Color(0xFF1E1B4B),
      tertiary: isDark ? FinColors.feeDark : FinColors.fee,
      onTertiary: Colors.white,
      error: isDark ? FinColors.expenseDark : FinColors.expense,
      onError: Colors.white,
      errorContainer: isDark ? const Color(0xFF4C0519) : const Color(0xFFFFE4E6),
      onErrorContainer:
          isDark ? const Color(0xFFFFE4E6) : const Color(0xFF881337),
      surface: surface,
      onSurface: ink,
      surfaceContainerLowest: isDark ? const Color(0xFF05080F) : Colors.white,
      surfaceContainerLow: bg,
      surfaceContainer: surfaceAlt,
      surfaceContainerHigh: surfaceAlt,
      surfaceContainerHighest: surfaceAlt,
      onSurfaceVariant: inkMuted,
      outline: border,
      outlineVariant: border,
      inverseSurface: ink,
      onInverseSurface: bg,
      shadow: Colors.black,
      scrim: Colors.black54,
    );

    final base = isDark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);

    final text = _textTheme(ink, inkMuted);

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      textTheme: text,
      primaryTextTheme: text,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        iconTheme: IconThemeData(color: ink, size: 22),
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: border),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceAlt,
        side: BorderSide(color: border),
        labelStyle: text.labelLarge,
        shape: const StadiumBorder(),
        padding:
            const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceAlt,
        hintStyle: text.bodyMedium?.copyWith(color: inkMuted),
        labelStyle: text.bodyMedium?.copyWith(color: inkMuted),
        floatingLabelStyle: text.labelLarge?.copyWith(color: primary),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.lg),
        border: _fieldBorder(border),
        enabledBorder: _fieldBorder(border),
        focusedBorder: _fieldBorder(primary, width: 1.6),
        errorBorder: _fieldBorder(scheme.error),
        focusedErrorBorder: _fieldBorder(scheme.error, width: 1.6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.md),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          side: BorderSide(color: border),
          foregroundColor: ink,
          textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.md),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: inkMuted,
        titleTextStyle: text.titleSmall,
        subtitleTextStyle: text.bodySmall?.copyWith(color: inkMuted),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: border,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: bg),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: primary.withValues(alpha: 0.14),
        height: 68,
        labelTextStyle: WidgetStatePropertyAll(
          text.labelSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: surfaceAlt,
        linearMinHeight: 10,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: surfaceAlt,
        thumbColor: primary,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : inkMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? primary : surfaceAlt,
        ),
      ),
    );
  }

  static OutlineInputBorder _fieldBorder(Color c, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        borderSide: BorderSide(color: c, width: width),
      );

  static TextTheme _textTheme(Color ink, Color muted) {
    // The app bundles no downloaded fonts (it must work fully offline), so the
    // typographic voice comes from weight, tracking and size discipline.
    TextStyle s(
      double size,
      FontWeight w, {
      double? tracking,
      double? height,
      Color? color,
    }) =>
        TextStyle(
          fontSize: size,
          fontWeight: w,
          letterSpacing: tracking,
          height: height,
          color: color ?? ink,
        );

    return TextTheme(
      displaySmall: s(36, FontWeight.w700, tracking: -1.0, height: 1.1),
      headlineLarge: s(30, FontWeight.w700, tracking: -0.8, height: 1.15),
      headlineMedium: s(26, FontWeight.w700, tracking: -0.6, height: 1.2),
      headlineSmall: s(22, FontWeight.w700, tracking: -0.4, height: 1.25),
      titleLarge: s(19, FontWeight.w700, tracking: -0.3),
      titleMedium: s(16, FontWeight.w600, tracking: -0.1),
      titleSmall: s(15, FontWeight.w600),
      bodyLarge: s(16, FontWeight.w400, height: 1.45),
      bodyMedium: s(14, FontWeight.w400, height: 1.45),
      bodySmall: s(12.5, FontWeight.w400, height: 1.4, color: muted),
      labelLarge: s(13.5, FontWeight.w600),
      labelMedium: s(12, FontWeight.w600, tracking: 0.2),
      labelSmall: s(11, FontWeight.w600, tracking: 0.4, color: muted),
    );
  }
}

/// Convenience accessors used across the UI layer.
extension FinThemeX on BuildContext {
  ThemeData get t => Theme.of(this);
  TextTheme get text => Theme.of(this).textTheme;
  ColorScheme get c => Theme.of(this).colorScheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  Color get incomeColor => isDark ? FinColors.incomeDark : FinColors.income;
  Color get expenseColor => isDark ? FinColors.expenseDark : FinColors.expense;
  Color get feeColor => isDark ? FinColors.feeDark : FinColors.fee;
  Color get transferColor =>
      isDark ? FinColors.transferDark : FinColors.transfer;
}
