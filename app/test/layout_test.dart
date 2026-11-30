import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:park_n_charge/core/theme.dart';
import 'package:park_n_charge/shared/widgets.dart';

void main() {
  for (final brightness in Brightness.values)
    for (final width in [320.0, 390.0, 720.0]) {
      testWidgets(
        'Core controls fit ${brightness.name}, width $width, 200% text',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: appTheme(brightness),
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 900),
                  textScaler: const TextScaler.linear(2),
                ),
                child: Scaffold(
                  body: PageBody(
                    children: [
                      const Info(
                        'A payment is awaiting verification. Check the existing attempt before starting another charge.',
                      ),
                      const StatusPill('completion_pending'),
                      const Facts({
                        'Price': 'PKR 1,250.50',
                        'Policy': 'Approved booking terms remain with this reservation',
                      }),
                      TaskButton(
                        label: 'Check existing payment',
                        task: (_) async {},
                      ),
                      const TextField(
                        decoration: InputDecoration(
                          labelText: 'Wallet phone number',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final button = find.widgetWithText(
            FilledButton,
            'Check existing payment',
          );
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        },
      );
    }
  test(
    'Theme text and message containers meet 4.5:1 contrast in both themes',
    () {
      for (final b in Brightness.values) {
        final colors = appTheme(b).colorScheme;
        for (final pair in [
          (colors.onSurface, colors.surface),
          (colors.onSurfaceVariant, colors.surface),
          (colors.onPrimary, colors.primary),
          (colors.onPrimaryContainer, colors.primaryContainer),
          (colors.onSecondaryContainer, colors.secondaryContainer),
          (colors.onErrorContainer, colors.errorContainer),
          (colors.onError, colors.error),
        ]) {
          final x = pair.$1.computeLuminance(), y = pair.$2.computeLuminance();
          final contrast = (x > y
              ? (x + 0.05) / (y + 0.05)
              : (y + 0.05) / (x + 0.05));
          expect(contrast, greaterThanOrEqualTo(4.5));
        }
      }
    },
  );
}
