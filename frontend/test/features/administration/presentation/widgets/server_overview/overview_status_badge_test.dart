import 'package:beenaround/app/theme/app_colors.dart';
import 'package:beenaround/app/theme/app_theme.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_status_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpBadge(
    WidgetTester tester, {
    required OverviewStatusTone tone,
    required String label,
    Brightness brightness = Brightness.light,
    double width = 240,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: OverviewStatusBadge(label: label, tone: tone),
              ),
            ),
          ),
        ),
      ),
    );
  }

  const icons = <OverviewStatusTone, IconData>{
    OverviewStatusTone.positive: Icons.check_circle_outline,
    OverviewStatusTone.warning: Icons.warning_amber_rounded,
    OverviewStatusTone.negative: Icons.error_outline,
    OverviewStatusTone.neutral: Icons.help_outline,
  };

  const labels = <OverviewStatusTone, String>{
    OverviewStatusTone.positive: 'Operational',
    OverviewStatusTone.warning: 'Migration required',
    OverviewStatusTone.negative: 'Unavailable',
    OverviewStatusTone.neutral: 'Unknown',
  };

  for (final tone in OverviewStatusTone.values) {
    testWidgets('renders text and icon for $tone', (tester) async {
      await pumpBadge(tester, tone: tone, label: labels[tone]!);

      expect(find.text(labels[tone]!), findsOneWidget);
      expect(find.byIcon(icons[tone]!), findsOneWidget);
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('uses semantic success color in $brightness mode', (
      tester,
    ) async {
      await pumpBadge(
        tester,
        tone: OverviewStatusTone.positive,
        label: 'Operational',
        brightness: brightness,
      );

      final icon = tester.widget<Icon>(find.byIcon(Icons.check_circle_outline));

      final expectedColor = brightness == Brightness.dark
          ? AppColors.darkSuccess
          : AppColors.lightSuccess;

      expect(icon.color, expectedColor);
    });

    testWidgets('uses semantic warning color in $brightness mode', (
      tester,
    ) async {
      await pumpBadge(
        tester,
        tone: OverviewStatusTone.warning,
        label: 'Migration required',
        brightness: brightness,
      );

      final context = tester.element(find.byType(OverviewStatusBadge));

      final icon = tester.widget<Icon>(
        find.byIcon(Icons.warning_amber_rounded),
      );

      expect(
        icon.color,
        brightness == Brightness.dark
            ? AppColors.darkWarning
            : AppColors.lightWarning,
      );
    });

    testWidgets('uses theme error color in $brightness mode', (tester) async {
      await pumpBadge(
        tester,
        tone: OverviewStatusTone.negative,
        label: 'Unavailable',
        brightness: brightness,
      );

      final context = tester.element(find.byType(OverviewStatusBadge));

      final icon = tester.widget<Icon>(find.byIcon(Icons.error_outline));

      expect(icon.color, Theme.of(context).colorScheme.error);
    });

    testWidgets('uses neutral text color in $brightness mode', (tester) async {
      await pumpBadge(
        tester,
        tone: OverviewStatusTone.neutral,
        label: 'Unknown',
        brightness: brightness,
      );

      final context = tester.element(find.byType(OverviewStatusBadge));

      final icon = tester.widget<Icon>(find.byIcon(Icons.help_outline));

      expect(icon.color, Theme.of(context).colorScheme.onSurfaceVariant);
    });
  }

  testWidgets('supports narrow layouts and larger text scales', (tester) async {
    await pumpBadge(
      tester,
      tone: OverviewStatusTone.warning,
      label: 'Migration required',
      width: 160,
      textScale: 2,
    );

    expect(find.text('Migration required'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
