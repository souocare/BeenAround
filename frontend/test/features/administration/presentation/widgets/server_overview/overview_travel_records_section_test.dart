import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_metric_card.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_metric_grid.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_travel_records_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../fixtures/admin_overview_fixture.dart';
import 'overview_section_test_helper.dart';

void main() {
  const populatedRecords = AdminTravelRecordsOverview(
    countryVisitsCount: 1234,
    cityVisitsCount: 5678,
    flightsCount: 901,
    tripsCount: 23,
  );

  const emptyRecords = AdminTravelRecordsOverview(
    countryVisitsCount: 0,
    cityVisitsCount: 0,
    flightsCount: 0,
    tripsCount: 0,
  );

  Future<void> pumpTravelRecords(
    WidgetTester tester, {
    AdminTravelRecordsOverview? travelRecords = populatedRecords,
    double width = 600,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) {
    return pumpOverviewSection(
      tester,
      width: width,
      textScale: textScale,
      brightness: brightness,
      child: OverviewTravelRecordsSection(travelRecords: travelRecords),
    );
  }

  Finder findMetric(String label) {
    return find.byWidgetPredicate(
      (widget) => widget is OverviewMetricCard && widget.label == label,
    );
  }

  Finder findMetricText(String label, String value) {
    return find.descendant(of: findMetric(label), matching: find.text(value));
  }

  OverviewMetricCard readMetric(WidgetTester tester, String label) {
    return tester.widget<OverviewMetricCard>(findMetric(label));
  }

  int firstRowCount(WidgetTester tester) {
    final cards = find.byType(OverviewMetricCard);

    final firstTop = tester.getTopLeft(cards.first).dy;

    var count = 0;

    for (var index = 0; index < cards.evaluate().length; index++) {
      final top = tester.getTopLeft(cards.at(index)).dy;

      if ((top - firstTop).abs() < 0.1) {
        count++;
      }
    }

    return count;
  }

  testWidgets('renders all four travel record metrics', (tester) async {
    final overview = createAdminOverview();

    await pumpTravelRecords(tester, travelRecords: overview.travelRecords);

    expect(find.text('TRAVEL RECORDS'), findsOneWidget);
    expect(find.byType(OverviewMetricGrid), findsOneWidget);
    expect(find.byType(OverviewMetricCard), findsNWidgets(4));

    expect(find.text('Country Visits'), findsOneWidget);
    expect(find.text('City Visits'), findsOneWidget);
    expect(find.text('Flights'), findsOneWidget);
    expect(find.text('Trips'), findsOneWidget);
  });

  const metricCases = {
    'Country Visits': (value: 1234, formatted: '1,234', icon: Icons.public),
    'City Visits': (
      value: 5678,
      formatted: '5,678',
      icon: Icons.location_city_outlined,
    ),
    'Flights': (value: 901, formatted: '901', icon: Icons.flight_outlined),
    'Trips': (value: 23, formatted: '23', icon: Icons.luggage_outlined),
  };

  for (final entry in metricCases.entries) {
    testWidgets('renders the correct ${entry.key} metric', (tester) async {
      await pumpTravelRecords(tester);

      final metric = readMetric(tester, entry.key);

      expect(metric.value, entry.value.value);
      expect(metric.icon, entry.value.icon);

      expect(findMetricText(entry.key, entry.value.formatted), findsOneWidget);
    });
  }

  testWidgets('explains the scope of instance-wide travel records', (
    tester,
  ) async {
    await pumpTravelRecords(tester);

    expect(
      find.text(
        'Stored travel records across all accounts, including disabled '
        'accounts. Visit counts represent records, not unique destinations.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('uses visit terminology instead of unique destination counts', (
    tester,
  ) async {
    await pumpTravelRecords(tester);

    expect(find.text('Country Visits'), findsOneWidget);
    expect(find.text('City Visits'), findsOneWidget);

    expect(find.text('Countries Visited'), findsNothing);
    expect(find.text('Cities Visited'), findsNothing);
  });

  testWidgets('explains that flights include planned and flown records', (
    tester,
  ) async {
    await pumpTravelRecords(tester);

    expect(
      findMetricText('Flights', 'Planned and flown flights.'),
      findsOneWidget,
    );
  });

  testWidgets('renders all metric descriptions', (tester) async {
    await pumpTravelRecords(tester);

    expect(
      findMetricText('Country Visits', 'Recorded country visits.'),
      findsOneWidget,
    );

    expect(
      findMetricText('City Visits', 'Recorded city visits.'),
      findsOneWidget,
    );

    expect(
      findMetricText('Flights', 'Planned and flown flights.'),
      findsOneWidget,
    );

    expect(findMetricText('Trips', 'Stored trips.'), findsOneWidget);
  });

  testWidgets('preserves valid zero travel record counts', (tester) async {
    await pumpTravelRecords(tester, travelRecords: emptyRecords);

    expect(find.text('0'), findsNWidgets(4));
    expect(find.text('Unavailable'), findsNothing);
  });

  testWidgets('renders unavailable travel records without fabricated counts', (
    tester,
  ) async {
    await pumpTravelRecords(tester, travelRecords: null);

    expect(find.text('Unavailable'), findsNWidgets(4));
    expect(find.text('0'), findsNothing);

    for (final label in metricCases.keys) {
      expect(readMetric(tester, label).value, isNull);

      expect(findMetricText(label, 'Unavailable'), findsOneWidget);
    }
  });

  testWidgets('preserves zero and non-zero counts independently', (
    tester,
  ) async {
    await pumpTravelRecords(
      tester,
      travelRecords: const AdminTravelRecordsOverview(
        countryVisitsCount: 0,
        cityVisitsCount: 25,
        flightsCount: 0,
        tripsCount: 3,
      ),
    );

    expect(findMetricText('Country Visits', '0'), findsOneWidget);

    expect(findMetricText('City Visits', '25'), findsOneWidget);

    expect(findMetricText('Flights', '0'), findsOneWidget);

    expect(findMetricText('Trips', '3'), findsOneWidget);

    expect(find.text('Unavailable'), findsNothing);
  });

  testWidgets('preserves the intended metric order', (tester) async {
    await pumpTravelRecords(tester);

    final labels = tester
        .widgetList<OverviewMetricCard>(find.byType(OverviewMetricCard))
        .map((metric) => metric.label)
        .toList();

    expect(labels, ['Country Visits', 'City Visits', 'Flights', 'Trips']);
  });

  const layoutCases = <int, int>{280: 1, 400: 2, 750: 3, 1000: 4};

  for (final entry in layoutCases.entries) {
    testWidgets('uses ${entry.value} columns at ${entry.key} pixels', (
      tester,
    ) async {
      await pumpTravelRecords(tester, width: entry.key.toDouble());

      expect(firstRowCount(tester), entry.value);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('reduces column count for increased text scale', (tester) async {
    await pumpTravelRecords(tester, width: 1000, textScale: 2);

    expect(firstRowCount(tester), 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports narrow layouts with increased text scale', (
    tester,
  ) async {
    await pumpTravelRecords(tester, width: 280, textScale: 2);

    expect(firstRowCount(tester), 1);

    await tester.ensureVisible(findMetric('Trips'));

    await tester.pumpAndSettle();

    expect(findMetricText('Trips', '23'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets('supports unavailable values with increased text scale', (
    tester,
  ) async {
    await pumpTravelRecords(
      tester,
      travelRecords: null,
      width: 280,
      textScale: 2,
    );

    await tester.ensureVisible(findMetric('Trips'));

    await tester.pumpAndSettle();

    expect(find.text('Unavailable'), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('renders correctly in $brightness mode', (tester) async {
      await pumpTravelRecords(tester, brightness: brightness);

      expect(find.byType(OverviewMetricCard), findsNWidgets(4));

      expect(findMetricText('Country Visits', '1,234'), findsOneWidget);

      expect(findMetricText('Trips', '23'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  }
}
