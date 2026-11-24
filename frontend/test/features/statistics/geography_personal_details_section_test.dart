import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_personal_details_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePersonalDetailsSectionRepository extends Fake
    implements StatisticsRepository {
  FakePersonalDetailsSectionRepository({
    GeographyPersonalDetails? details,
    this.error,
  }) : details = details ?? testPersonalDetails;

  GeographyPersonalDetails details;
  Exception? error;

  int requestCount = 0;

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return details;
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
  Future<GeographyMilestones> getGeographyMilestones() {
    throw UnimplementedError();
  }
}

final testPersonalDetails = GeographyPersonalDetails.fromJson({
  'residences': {
    'country_count': 2,
    'city_count': 2,
    'residence_count': 4,
    'countries': [
      {'country_code': 'FR', 'country_name': 'France', 'cities': []},
      {
        'country_code': 'PT',
        'country_name': 'Portugal',
        'cities': [
          {'city_id': 2267057, 'city_name': 'Lisbon'},
          {'city_id': 2735943, 'city_name': 'Porto'},
        ],
      },
    ],
  },
  'wishlist': {
    'country_count': 1,
    'city_count': 1,
    'countries': [
      {'country_code': 'JP', 'country_name': 'Japan'},
    ],
    'cities': [
      {
        'city_id': 2988507,
        'city_name': 'Paris',
        'country_code': 'FR',
        'country_name': 'France',
      },
    ],
  },
});

final emptyPersonalDetails = GeographyPersonalDetails.fromJson({
  'residences': {
    'country_count': 0,
    'city_count': 0,
    'residence_count': 0,
    'countries': [],
  },
  'wishlist': {
    'country_count': 0,
    'city_count': 0,
    'countries': [],
    'cities': [],
  },
});

Widget buildTestWidget(FakePersonalDetailsSectionRepository repository) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: GeographyPersonalDetailsSection()),
      ),
    ),
  );
}

void main() {
  testWidgets('loads and displays residences and wishlist', (tester) async {
    final repository = FakePersonalDetailsSectionRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    // Residences.
    expect(find.text("PLACES I'VE LIVED"), findsOneWidget);
    expect(find.text('2 countries · 2 cities'), findsOneWidget);
    expect(find.text('4 residence records'), findsOneWidget);

    expect(find.text('Portugal'), findsOneWidget);
    expect(find.text('Lisbon · Porto'), findsOneWidget);

    // Wishlist.
    expect(find.text('TRAVEL WISHLIST'), findsOneWidget);
    expect(find.text('1 country · 1 city'), findsOneWidget);

    expect(find.text('Japan'), findsOneWidget);
    expect(find.text('Paris'), findsOneWidget);

    // Only one request for both data groups.
    expect(repository.requestCount, 1);
  });

  testWidgets('displays independent empty states', (tester) async {
    final repository = FakePersonalDetailsSectionRepository(
      details: emptyPersonalDetails,
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text("PLACES I'VE LIVED"), findsOneWidget);
    expect(find.text('TRAVEL WISHLIST'), findsOneWidget);

    expect(find.text('No residences recorded yet'), findsOneWidget);

    expect(find.text('Your wishlist is empty'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('displays an isolated error state', (tester) async {
    final repository = FakePersonalDetailsSectionRepository(
      error: Exception('Network failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(
      find.text('Unable to load geographic personal details.'),
      findsOneWidget,
    );

    expect(find.widgetWithText(FilledButton, 'Try Again'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('recovers after retry without recreating the section', (
    tester,
  ) async {
    final repository = FakePersonalDetailsSectionRepository(
      error: Exception('Temporary network failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(
      find.text('Unable to load geographic personal details.'),
      findsOneWidget,
    );

    expect(repository.requestCount, 1);

    // Simulate connectivity recovery.
    repository.error = null;

    final retryButton = find.widgetWithText(FilledButton, 'Try Again');

    await tester.tap(retryButton);
    await tester.pumpAndSettle();

    expect(find.text("PLACES I'VE LIVED"), findsOneWidget);
    expect(find.text('TRAVEL WISHLIST'), findsOneWidget);

    expect(find.text('Portugal'), findsOneWidget);
    expect(find.text('Japan'), findsOneWidget);

    expect(repository.requestCount, 2);
  });

  testWidgets('shows residences even when wishlist is empty', (tester) async {
    final repository = FakePersonalDetailsSectionRepository(
      details: GeographyPersonalDetails(
        residences: testPersonalDetails.residences,
        wishlist: emptyPersonalDetails.wishlist,
      ),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Portugal'), findsOneWidget);

    expect(find.text('Your wishlist is empty'), findsOneWidget);
  });

  testWidgets('shows wishlist even when residences are empty', (tester) async {
    final repository = FakePersonalDetailsSectionRepository(
      details: GeographyPersonalDetails(
        residences: emptyPersonalDetails.residences,
        wishlist: testPersonalDetails.wishlist,
      ),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('No residences recorded yet'), findsOneWidget);

    expect(find.text('Japan'), findsOneWidget);
    expect(find.text('Paris'), findsOneWidget);
  });
}
