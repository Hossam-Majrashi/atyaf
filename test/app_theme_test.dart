import 'package:atyaf/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('Disabled buttons dim existing palette colors in $brightness', () {
      final theme = AppTheme.build(brightness);
      final expectedSurface = brightness == Brightness.dark
          ? const Color(0xFF232627)
          : const Color(0xFFFEFEFE);
      final expectedText = brightness == Brightness.dark
          ? const Color(0xFFCDCCCA)
          : const Color(0xFF212327);
      final styles = [
        theme.filledButtonTheme.style!,
        theme.outlinedButtonTheme.style!,
        theme.textButtonTheme.style!,
        theme.iconButtonTheme.style!,
      ];
      for (final style in styles) {
        final enabledFg = style.foregroundColor!.resolve(const {});
        final disabledFg = style.foregroundColor!.resolve({
          WidgetState.disabled,
        });
        final enabledBg = style.backgroundColor!.resolve(const {});
        final disabledBg = style.backgroundColor!.resolve({
          WidgetState.disabled,
        });
        expect(enabledFg, expectedText);
        expect(enabledBg, expectedSurface);
        expect(disabledFg, expectedText.withValues(alpha: 0.38));
        expect(disabledBg, expectedSurface.withValues(alpha: 0.55));
        expect(disabledFg!.a, lessThan(enabledFg!.a));
      }
    });
  }
}
