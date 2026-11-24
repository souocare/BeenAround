import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_milestones_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeMilestonesSectionRepository extends Fake
    implements StatisticsRepository {
  FakeMilestonesSectionRepository({GeographyMilestones? milestones, this.error})
    : milestones = milestones ?? testMilestones;

  GeographyMilestones milestones;
  Exception? error;

  int requestCount = 0;

  @override
  Future<GeographyMilestones> getGeographyMilestones() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return milestones;
  }

  @override
  Future<StatisticsOverview> getOverview() {
    throw UnimplementedError();
  }

  @override
  Future<StatisticsTimeline> getTimeline() {
    throw UnimplementedError();
  }

  @override
  Future<StatisticsHighlights> getHighlights() {
    throw UnimplementedError();
  }

  @override
  Future<GeographyRankings> getGeographyRankings() {
    throw UnimplementedError();
  }

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() {
    throw UnimplementedError(
      'Geography Personal Details are not used by this test.',
    );
  }
}

final testMilestones = GeographyMilestones.fromJson({
  'first_country': {
    'status': 'known',
    'destination': {'country_code': 'PT', 'country_name': 'Portugal'},
    'date': '2018-01-01',
    'precision': 'year',
    'earliest_possible': '2018-01-01',
    'latest_possible': '2018-12-31',
  },
  'latest_new_country': {
    'status': 'known',
    'destination': {'country_code': 'JP', 'country_name': 'Japan'},
    'date': '2026-10-01',
    'precision': 'month',
    'earliest_possible': '2026-10-01',
    'latest_possible': '2026-10-31',
  },
  'first_city': {
    'status': 'known',
    'destination': {
      'city_id': 2267057,
      'city_name': 'Lisbon',
      'country_code': 'PT',
      'country_name': 'Portugal',
    },
    'date': '2018-06-15',
    'precision': 'day',
    'earliest_possible': '2018-06-15',
    'latest_possible': '2018-06-15',
  },
  'latest_new_city': {
    'status': 'ambiguous',
    'destination': null,
    'date': null,
    'precision': null,
    'earliest_possible': null,
    'latest_possible': null,
  },
});

final emptyMilestones = GeographyMilestones.fromJson({
  'first_country': {'status': 'unavailable'},
  'latest_new_country': {'status': 'unavailable'},
  'first_city': {'status': 'unavailable'},
  'latest_new_city': {'status': 'unavailable'},
});

Widget buildTestWidget(FakeMilestonesSectionRepository repository) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: GeographyMilestonesSection()),
      ),
    ),
  );
}

void main() {
  testWidgets('loads and displays all four milestones', (tester) async {
    final repository = FakeMilestonesSectionRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('GEOGRAPHIC MILESTONES'), findsOneWidget);

    expect(find.text('FIRST COUNTRY VISITED'), findsOneWidget);
    expect(find.text('LATEST NEW COUNTRY'), findsOneWidget);
    expect(find.text('FIRST CITY VISITED'), findsOneWidget);
    expect(find.text('LATEST NEW CITY'), findsOneWidget);

    expect(find.text('Portugal'), findsNWidgets(2));
    expect(find.text('Japan'), findsOneWidget);
    expect(find.text('Lisbon'), findsOneWidget);

    expect(find.text('2018'), findsOneWidget);
    expect(find.text('October 2026'), findsOneWidget);
    expect(find.text('15 June 2018'), findsOneWidget);

    expect(find.text('Date uncertain'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('displays unavailable milestones without inventing data', (
    tester,
  ) async {
    final repository = FakeMilestonesSectionRepository(
      milestones: emptyMilestones,
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('GEOGRAPHIC MILESTONES'), findsOneWidget);

    expect(find.text('Not available yet'), findsNWidgets(4));
    expect(find.text('No recorded visits yet'), findsNWidgets(4));

    expect(repository.requestCount, 1);
  });

  testWidgets('displays an isolated error state', (tester) async {
    final repository = FakeMilestonesSectionRepository(
      error: Exception('Network failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load geographic milestones.'), findsOneWidget);

    expect(find.widgetWithText(FilledButton, 'Try Again'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('retries successfully after an error', (tester) async {
    final repository = FakeMilestonesSectionRepository(
      error: Exception('Temporary failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load geographic milestones.'), findsOneWidget);

    expect(repository.requestCount, 1);

    // Simulate connectivity recovery.
    repository.error = null;

    final retryButton = find.widgetWithText(FilledButton, 'Try Again');

    expect(retryButton, findsOneWidget);

    await tester.tap(retryButton);
    await tester.pumpAndSettle();

    expect(find.text('GEOGRAPHIC MILESTONES'), findsOneWidget);
    expect(find.text('Portugal'), findsNWidgets(2));
    expect(find.text('Japan'), findsOneWidget);

    expect(repository.requestCount, 2);
  });
}
