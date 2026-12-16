import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// Text styles for metrics and model metadata.
abstract final class FastelText {
  static const mono = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontFeatures: [FontFeature.tabularFigures()],
    height: 1.2,
  );

  static const overline = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.9,
  );
}

ThemeData buildFastelTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final bg = dark ? FastelPalette.voidBg : FastelPalette.lightBg;
  final fg = dark ? FastelPalette.text : FastelPalette.lightText;
  final surface = dark ? FastelPalette.surface : const Color(0xFFF7F7F7);
  final surfaceHigh =
      dark ? FastelPalette.surfaceHigh : const Color(0xFFEDEDED);
  final muted = dark ? FastelPalette.muted : const Color(0xFF5D5D5D);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: dark ? const Color(0xFFF2F2F2) : const Color(0xFF1A1A1A),
    onPrimary: dark ? const Color(0xFF141414) : const Color(0xFFFFFFFF),
    secondary: FastelPalette.secondary,
    onSecondary: const Color(0xFF141414),
    error: FastelPalette.danger,
    onError: const Color(0xFFFFFFFF),
    surface: surface,
    onSurface: fg,
    surfaceContainerHighest: surfaceHigh,
    onSurfaceVariant: muted,
    outline: dark ? FastelPalette.stroke : const Color(0xFFDCDCDC),
    tertiary: FastelPalette.accent,
    onTertiary: const Color(0xFF241A00),
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    fontFamily: 'Segoe UI',
    visualDensity: VisualDensity.compact,
    splashFactory: NoSplash.splashFactory,
  );

  final textTheme = base.textTheme
      .apply(fontFamily: 'Segoe UI', bodyColor: fg, displayColor: fg)
      .copyWith(
        displaySmall: base.textTheme.displaySmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          fontSize: 18,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 14.5,
        ),
        titleSmall: base.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 13.5, height: 1.5),
        bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 12),
        labelLarge: base.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 13,
          letterSpacing: 0,
        ),
      );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(8),
  );

  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 52,
      titleTextStyle: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: FastelPalette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: scheme.outline),
      ),
    ),
    dividerTheme: DividerThemeData(color: scheme.outline, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        shape: buttonShape,
        textStyle: textTheme.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        shape: buttonShape,
        side: BorderSide(color: scheme.outline),
        textStyle: textTheme.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        shape: buttonShape,
        textStyle: textTheme.labelLarge,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(32, 32),
        padding: const EdgeInsets.all(6),
        visualDensity: VisualDensity.compact,
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: surfaceHigh,
      side: BorderSide(color: scheme.outline),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w500),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surfaceHigh,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: scheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: scheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: scheme.onSurfaceVariant),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 56,
      backgroundColor: FastelPalette.surface,
      indicatorColor: FastelPalette.primary.withValues(alpha: 0.08),
      surfaceTintColor: Colors.transparent,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStatePropertyAll(
        textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 20,
          color: states.contains(WidgetState.selected)
              ? FastelPalette.text
              : muted,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: surfaceHigh,
      contentTextStyle: textTheme.bodyMedium,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: FastelPalette.primary,
      linearTrackColor: Color(0x33FFFFFF),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: FastelPalette.surfaceHigh,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: scheme.outline),
      ),
      textStyle: textTheme.bodySmall,
    ),
    sliderTheme: base.sliderTheme.copyWith(
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
    ),
  );
}
