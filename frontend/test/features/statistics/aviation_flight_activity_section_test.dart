import 'package:beenaround/features/statistics/domain/aviation_flight_activity.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/presentation/widgets/aviation_flight_activity_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeFlightActivityRepository extends Fake
    implements StatisticsRepository {
  FakeFlightActivityRepository({AviationFlightActivity? activity, this.error})
    : activity = activity ?? testActivity;

  AviationFlightActivity activity;
  Exception? error;
  int requestCount = 0;

  @override
  Future<AviationFlightActivity> getAviationFlightActivity() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return activity;
  }
}

final testActivity = AviationFlightActivity.fromJson({
  'years': [
    {
      'year': 2026,
      'flights': 18,
      'distance_km': 32450.2,
      'flights_with_distance': 16,
    },
    {
      'year': 2025,
      'flights': 14,
      'distance_km': 24870.5,
      'flights_with_distance': 14,
    },
    {'year': 2024, 'flights': 3, 'distance_km': 0, 'flights_with_distance': 0},
  ],
});

final emptyActivity = AviationFlightActivity.fromJson({'years': []});

Widget buildTestWidget(FakeFlightActivityRepository repository) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: AviationFlightActivitySection(),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('loads and displays annual flight activity', (tester) async {
    final repository = FakeFlightActivityRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('FLIGHT ACTIVITY'), findsOneWidget);

    expect(find.text('2026'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    expect(find.text('2024'), findsOneWidget);

    expect(find.text('18 flights'), findsOneWidget);
    expect(find.text('14 flights'), findsOneWidget);
    expect(find.text('3 flights'), findsOneWidget);

    expect(find.text('32,450 km'), findsOneWidget);
    expect(find.text('24,871 km'), findsOneWidget);
    expect(find.text('0 km'), findsOneWidget);

    expect(
      find.text('Distance available for 16 of 18 flights'),
      findsOneWidget,
    );

    expect(find.text('Distance available for 0 of 3 flights'), findsOneWidget);

    // Full coverage must not display an incomplete-data notice.
    expect(find.text('Distance available for 14 of 14 flights'), findsNothing);

    expect(repository.requestCount, 1);
  });

  testWidgets('renders bars proportional to annual flight counts', (
    tester,
  ) async {
    final repository = FakeFlightActivityRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    final bars = tester
        .widgetList<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        )
        .toList();

    expect(bars, hasLength(3));

    expect(bars[0].value, 1.0);
    expect(bars[1].value, closeTo(14 / 18, 0.0001));
    expect(bars[2].value, closeTo(3 / 18, 0.0001));
  });

  testWidgets('shows a single empty state without completed flights', (
    tester,
  ) async {
    final repository = FakeFlightActivityRepository(activity: emptyActivity);

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('FLIGHT ACTIVITY'), findsOneWidget);
    expect(find.text('No flight activity yet'), findsOneWidget);

    expect(find.byType(LinearProgressIndicator), findsNothing);

    expect(repository.requestCount, 1);
  });

  testWidgets('shows an error when the API fails', (tester) async {
    final repository = FakeFlightActivityRepository(
      error: Exception('Network unavailable'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load flight activity.'), findsOneWidget);

    expect(find.widgetWithText(FilledButton, 'Try Again'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('retry loads activity without recreating the section', (
    tester,
  ) async {
    final repository = FakeFlightActivityRepository(
      error: Exception('Temporary error'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(repository.requestCount, 1);

    repository.error = null;

    await tester.tap(find.widgetWithText(FilledButton, 'Try Again'));

    await tester.pumpAndSettle();

    expect(find.text('FLIGHT ACTIVITY'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);

    expect(repository.requestCount, 2);
  });
  testWidgets('supports a year with a single completed flight', (tester) async {
    final repository = FakeFlightActivityRepository(
      activity: AviationFlightActivity.fromJson({
        'years': [
          {
            'year': 2025,
            'flights': 1,
            'distance_km': 277.8,
            'flights_with_distance': 1,
          },
        ],
      }),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('1 flight'), findsOneWidget);
    expect(find.text('278 km'), findsOneWidget);

    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );

    expect(bar.value, 1.0);
  });
}
