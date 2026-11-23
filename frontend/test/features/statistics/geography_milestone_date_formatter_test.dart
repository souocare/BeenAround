import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_milestone_date_formatter.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  GeographicMilestone<CountryMilestoneDestination> milestone(
    Map<String, dynamic> json,
  ) {
    return GeographicMilestone.fromJson(
      json,
      parseDestination: CountryMilestoneDestination.fromJson,
    );
  }

  const country = {'country_code': 'PT', 'country_name': 'Portugal'};

  test('formats year precision without inventing month or day', () {
    final value = milestone({
      'status': 'known',
      'destination': country,
      'date': '2018-01-01',
      'precision': 'year',
      'earliest_possible': '2018-01-01',
      'latest_possible': '2018-12-31',
    });

    expect(GeographyMilestoneDateFormatter.format(value), '2018');
  });

  test('formats month precision without inventing a day', () {
    final value = milestone({
      'status': 'known',
      'destination': country,
      'date': '2026-10-01',
      'precision': 'month',
      'earliest_possible': '2026-10-01',
      'latest_possible': '2026-10-31',
    });

    expect(GeographyMilestoneDateFormatter.format(value), 'October 2026');
  });

  test('formats exact day precision', () {
    final value = milestone({
      'status': 'known',
      'destination': country,
      'date': '2024-06-15',
      'precision': 'day',
      'earliest_possible': '2024-06-15',
      'latest_possible': '2024-06-15',
    });

    expect(GeographyMilestoneDateFormatter.format(value), '15 June 2024');
  });

  test('describes an uncertain interval without inventing a date', () {
    final value = milestone({
      'status': 'known',
      'destination': country,
      'date': null,
      'precision': null,
      'earliest_possible': '2024-01-01',
      'latest_possible': '2024-06-01',
    });

    expect(
      GeographyMilestoneDateFormatter.format(value),
      'Possibly between 1 January 2024 and 1 June 2024',
    );
  });

  test('describes ambiguous milestones', () {
    final value = milestone({'status': 'ambiguous'});

    expect(
      GeographyMilestoneDateFormatter.format(value),
      'Multiple destinations have overlapping dates',
    );
  });

  test('describes unavailable milestones', () {
    final value = milestone({'status': 'unavailable'});

    expect(
      GeographyMilestoneDateFormatter.format(value),
      'No recorded visits yet',
    );
  });
}
