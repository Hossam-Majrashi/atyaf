import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const accent = Color(0xFF8C87DF);
  static ThemeData build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final background = dark ? const Color(0xFF212327) : const Color(0xFFEFEEF1);
    final surface = dark ? const Color(0xFF232627) : const Color(0xFFFEFEFE);
    final text = dark ? const Color(0xFFCDCCCA) : const Color(0xFF212327);
    final border = dark ? const Color(0x14FFFFFF) : const Color(0x0F000000);
    const accentForeground = Color(0xFF212327);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
        ).copyWith(
          surface: surface,
          onSurface: text,
          primary: accent,
          onPrimary: accentForeground,
          outline: border,
          outlineVariant: border,
        );
    final buttonShape = WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
    const buttonPadding = WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    );
    final filledStyle = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? accent.withValues(alpha: 0.38)
            : accent,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? text.withValues(alpha: 0.38)
            : accentForeground,
      ),
      side: const WidgetStatePropertyAll(BorderSide.none),
      shape: buttonShape,
      padding: buttonPadding,
    );
    final outlinedStyle = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? surface.withValues(alpha: 0.55)
            : (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused))
            ? text.withValues(alpha: 0.05)
            : surface,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? text.withValues(alpha: 0.38)
            : text,
      ),
      side: WidgetStateProperty.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.disabled)
              ? border.withValues(alpha: 0.5)
              : states.contains(WidgetState.focused)
              ? accent
              : border,
        ),
      ),
      shape: buttonShape,
      padding: buttonPadding,
    );
    final textStyle = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? Colors.transparent
            : (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused))
            ? text.withValues(alpha: 0.06)
            : Colors.transparent,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? text.withValues(alpha: 0.38)
            : text,
      ),
      side: const WidgetStatePropertyAll(BorderSide.none),
      shape: buttonShape,
      padding: buttonPadding,
    );
    final iconStyle = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? Colors.transparent
            : (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused))
            ? text.withValues(alpha: 0.08)
            : Colors.transparent,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? text.withValues(alpha: 0.38)
            : text,
      ),
      side: const WidgetStatePropertyAll(BorderSide.none),
      shape: buttonShape,
      minimumSize: const WidgetStatePropertyAll(Size(40, 40)),
      fixedSize: const WidgetStatePropertyAll(Size(40, 40)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: border),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: filledStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(style: outlinedStyle),
      textButtonTheme: TextButtonThemeData(style: textStyle),
      iconButtonTheme: IconButtonThemeData(style: iconStyle),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: background,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: accent, width: 1.5),
        ),
      ),
      dividerTheme: DividerThemeData(color: border),
    );
  }
}
