import 'dart:math' as math;

import 'package:beenaround/app/theme/app_theme.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_information_card.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_metric_card.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_status_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../widgets/server_overview/overview_section_test_helper.dart';

const _normalTextMinimumContrast = 4.5;
const _largeTextMinimumContrast = 3.0;

double contrastRatio(Color foreground, Color background) {
  final effectiveForeground = Color.alphaBlend(foreground, background);

  final foregroundLuminance = effectiveForeground.computeLuminance();

  final backgroundLuminance = background.computeLuminance();

  final lighter = math.max(foregroundLuminance, backgroundLuminance);

  final darker = math.min(foregroundLuminance, backgroundLuminance);

  return (lighter + 0.05) / (darker + 0.05);
}

void expectContrast({
  required Color foreground,
  required Color background,
  required String description,
  double minimum = _normalTextMinimumContrast,
}) {
  final ratio = contrastRatio(foreground, background);

  expect(
    ratio,
    greaterThanOrEqualTo(minimum),
    reason:
        '$description: '
        '${ratio.toStringAsFixed(2)}:1 '
        '(minimum $minimum:1)',
  );
}

Color textColor(WidgetTester tester, String text) {
  final finder = find.text(text);

  expect(finder, findsOneWidget);

  final widget = tester.widget<Text>(finder);
  final context = tester.element(finder);

  final effectiveStyle = DefaultTextStyle.of(context).style.merge(widget.style);

  final color = effectiveStyle.color;

  expect(color, isNotNull, reason: 'Unable to resolve text color for "$text".');

  return color!;
}

void main() {
  group('Contrast calculation', () {
    test('black and white have a contrast ratio of 21', () {
      expect(contrastRatio(Colors.black, Colors.white), closeTo(21, 0.001));
    });

    test('identical colors have a contrast ratio of one', () {
      expect(contrastRatio(Colors.white, Colors.white), closeTo(1, 0.001));
    });

    test('contrast is symmetric for opaque colors', () {
      expect(
        contrastRatio(Colors.black, Colors.white),
        contrastRatio(Colors.white, Colors.black),
      );
    });

    test('transparent foreground is composited over background', () {
      expect(
        contrastRatio(Colors.transparent, Colors.white),
        closeTo(1, 0.001),
      );
    });
  });

  for (final brightness in Brightness.values) {
    final theme = brightness == Brightness.dark
        ? AppTheme.dark
        : AppTheme.light;

    final background = theme.scaffoldBackgroundColor;

    final cardBackground = theme.cardTheme.color ?? theme.colorScheme.surface;

    group('${brightness.name} server overview contrast', () {
      testWidgets('section heading meets normal text contrast', (tester) async {
        await pumpOverviewSection(
          tester,
          brightness: brightness,
          child: const OverviewSection(
            title: 'System Health',
            child: SizedBox(),
          ),
        );

        expectContrast(
          foreground: textColor(tester, 'SYSTEM HEALTH'),
          background: background,
          description: 'Section heading',
        );
      });

      testWidgets('section description meets normal text contrast', (
        tester,
      ) async {
        await pumpOverviewSection(
          tester,
          brightness: brightness,
          child: const OverviewSection(
            title: 'System Health',
            description: 'Latest server-reported checks.',
            child: SizedBox(),
          ),
        );

        expectContrast(
          foreground: textColor(tester, 'Latest server-reported checks.'),
          background: background,
          description: 'Section description',
        );
      });

      testWidgets('metric value meets large text contrast', (tester) async {
        await pumpOverviewSection(
          tester,
          brightness: brightness,
          child: const OverviewMetricCard(
            icon: Icons.people_outline,
            label: 'Registered Users',
            value: 1234,
          ),
        );

        expectContrast(
          foreground: textColor(tester, '1,234'),
          background: cardBackground,
          description: 'Metric value',
          minimum: _largeTextMinimumContrast,
        );
      });

      testWidgets('metric label meets normal text contrast', (tester) async {
        await pumpOverviewSection(
          tester,
          brightness: brightness,
          child: const OverviewMetricCard(
            icon: Icons.people_outline,
            label: 'Registered Users',
            value: 42,
          ),
        );

        expectContrast(
          foreground: textColor(tester, 'Registered Users'),
          background: cardBackground,
          description: 'Metric label',
        );
      });

      testWidgets('metric description meets normal text contrast', (
        tester,
      ) async {
        await pumpOverviewSection(
          tester,
          brightness: brightness,
          child: const OverviewMetricCard(
            icon: Icons.people_outline,
            label: 'Registered Users',
            value: 42,
            description: 'All registered accounts.',
          ),
        );

        expectContrast(
          foreground: textColor(tester, 'All registered accounts.'),
          background: cardBackground,
          description: 'Metric description',
        );
      });

      testWidgets('unavailable metric meets normal text contrast', (
        tester,
      ) async {
        await pumpOverviewSection(
          tester,
          brightness: brightness,
          child: const OverviewMetricCard(
            icon: Icons.people_outline,
            label: 'Registered Users',
            value: null,
          ),
        );

        expectContrast(
          foreground: textColor(tester, 'Unavailable'),
          background: cardBackground,
          description: 'Unavailable metric',
        );
      });

      testWidgets('information label meets normal text contrast', (
        tester,
      ) async {
        await pumpOverviewSection(
          tester,
          brightness: brightness,
          child: const OverviewInformationCard(
            children: [
              OverviewInformationRow(label: 'Database Engine', value: 'SQLite'),
            ],
          ),
        );

        expectContrast(
          foreground: textColor(tester, 'Database Engine'),
          background: cardBackground,
          description: 'Information label',
        );
      });

      testWidgets('information value meets normal text contrast', (
        tester,
      ) async {
        await pumpOverviewSection(
          tester,
          brightness: brightness,
          child: const OverviewInformationCard(
            children: [
              OverviewInformationRow(label: 'Database Engine', value: 'SQLite'),
            ],
          ),
        );

        expectContrast(
          foreground: textColor(tester, 'SQLite'),
          background: cardBackground,
          description: 'Information value',
        );
      });

      testWidgets('selectable revision meets normal text contrast', (
        tester,
      ) async {
        await pumpOverviewSection(
          tester,
          brightness: brightness,
          child: const OverviewInformationCard(
            children: [
              OverviewInformationRow(
                label: 'Current Revisions',
                value: 'b708dc362b9d',
                stacked: true,
                selectable: true,
              ),
            ],
          ),
        );

        final editable = tester.widget<EditableText>(find.byType(EditableText));

        final foreground = editable.style.color;

        expect(foreground, isNotNull);

        expectContrast(
          foreground: foreground!,
          background: cardBackground,
          description: 'Selectable revision',
        );
      });

      for (final tone in OverviewStatusTone.values) {
        testWidgets('${tone.name} badge meets normal text contrast', (
          tester,
        ) async {
          const label = 'Status';

          await pumpOverviewSection(
            tester,
            brightness: brightness,
            child: Card(
              child: OverviewStatusBadge(label: label, tone: tone),
            ),
          );

          final badgeContainer = find.descendant(
            of: find.byType(OverviewStatusBadge),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container && widget.decoration is BoxDecoration,
            ),
          );

          expect(badgeContainer, findsOneWidget);

          final container = tester.widget<Container>(badgeContainer);

          final decoration = container.decoration! as BoxDecoration;

          final tint = decoration.color;

          expect(tint, isNotNull);

          final effectiveBackground = Color.alphaBlend(tint!, cardBackground);

          expectContrast(
            foreground: textColor(tester, label),
            background: effectiveBackground,
            description: '${tone.name} badge',
          );
        });
      }

      test('error container text meets normal text contrast', () {
        expectContrast(
          foreground: theme.colorScheme.onErrorContainer,
          background: theme.colorScheme.errorContainer,
          description: 'Refresh failure notice',
        );
      });
    });
  }
}
