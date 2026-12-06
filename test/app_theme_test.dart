import 'package:atyaf/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    test(
      'Button hierarchy and disabled states preserve palette in $brightness',
      () {
        final theme = AppTheme.build(brightness);
        final expectedSurface = brightness == Brightness.dark
            ? const Color(0xFF232627)
            : const Color(0xFFFEFEFE);
        final expectedText = brightness == Brightness.dark
            ? const Color(0xFFCDCCCA)
            : const Color(0xFF212327);
        const expectedAccentForeground = Color(0xFF212327);

        final filled = theme.filledButtonTheme.style!;
        expect(filled.backgroundColor!.resolve(const {}), AppTheme.accent);
        expect(
          filled.backgroundColor!.resolve({WidgetState.disabled}),
          AppTheme.accent.withValues(alpha: 0.38),
        );
        expect(
          filled.foregroundColor!.resolve(const {}),
          expectedAccentForeground,
        );
        expect(
          filled.foregroundColor!.resolve({WidgetState.disabled}),
          expectedText.withValues(alpha: 0.38),
        );
        expect(filled.side!.resolve(const {}), BorderSide.none);

        final outlined = theme.outlinedButtonTheme.style!;
        expect(outlined.backgroundColor!.resolve(const {}), expectedSurface);
        expect(
          outlined.backgroundColor!.resolve({WidgetState.disabled}),
          expectedSurface.withValues(alpha: 0.55),
        );
        expect(outlined.foregroundColor!.resolve(const {}), expectedText);
        expect(
          outlined.foregroundColor!.resolve({WidgetState.disabled}),
          expectedText.withValues(alpha: 0.38),
        );

        for (final style in [
          theme.textButtonTheme.style!,
          theme.iconButtonTheme.style!,
        ]) {
          final enabledFg = style.foregroundColor!.resolve(const {});
          final disabledFg = style.foregroundColor!.resolve({
            WidgetState.disabled,
          });
          expect(enabledFg, expectedText);
          expect(disabledFg, expectedText.withValues(alpha: 0.38));
          expect(disabledFg!.a, lessThan(enabledFg!.a));
          expect(style.backgroundColor!.resolve(const {}), Colors.transparent);
          expect(style.side!.resolve(const {}), BorderSide.none);
        }

        final iconStyle = theme.iconButtonTheme.style!;
        expect(iconStyle.fixedSize!.resolve(const {}), const Size(40, 40));
        expect(
          iconStyle.backgroundColor!.resolve({WidgetState.hovered}),
          expectedText.withValues(alpha: 0.08),
        );
        expect(
          iconStyle.backgroundColor!.resolve({WidgetState.focused}),
          expectedText.withValues(alpha: 0.08),
        );
      },
    );
  }
}
