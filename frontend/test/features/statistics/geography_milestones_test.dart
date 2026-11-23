import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses known country and city milestones', () {
    final milestones = GeographyMilestones.fromJson({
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
      'latest_new_city': {'status': 'unavailable'},
    });

    expect(milestones.firstCountry.isKnown, isTrue);
    expect(milestones.firstCountry.destination?.countryName, 'Portugal');

    expect(milestones.firstCountry.precision, GeographicDatePrecision.year);

    expect(milestones.latestNewCountry.destination?.countryCode, 'JP');

    expect(
      milestones.latestNewCountry.precision,
      GeographicDatePrecision.month,
    );

    expect(milestones.firstCity.destination?.cityName, 'Lisbon');
    expect(milestones.firstCity.destination?.cityId, 2267057);

    expect(milestones.latestNewCity.isUnavailable, isTrue);
  });

  test('supports ambiguous milestones', () {
    final milestones = GeographyMilestones.fromJson({
      'first_country': {'status': 'ambiguous'},
      'latest_new_country': {'status': 'ambiguous'},
      'first_city': {'status': 'unavailable'},
      'latest_new_city': {'status': 'unavailable'},
    });

    expect(milestones.firstCountry.isAmbiguous, isTrue);
    expect(milestones.latestNewCountry.isAmbiguous, isTrue);
    expect(milestones.firstCountry.destination, isNull);
  });

  test('supports a known destination with an uncertain date', () {
    final milestones = GeographyMilestones.fromJson({
      'first_country': {
        'status': 'known',
        'destination': {'country_code': 'PT', 'country_name': 'Portugal'},
        'date': null,
        'precision': null,
        'earliest_possible': '2024-01-01',
        'latest_possible': '2024-06-01',
      },
      'latest_new_country': {'status': 'unavailable'},
      'first_city': {'status': 'unavailable'},
      'latest_new_city': {'status': 'unavailable'},
    });

    expect(milestones.firstCountry.isKnown, isTrue);
    expect(milestones.firstCountry.recordedDate, isNull);
    expect(milestones.firstCountry.precision, isNull);

    expect(milestones.firstCountry.earliestPossible, DateTime(2024, 1, 1));

    expect(milestones.firstCountry.latestPossible, DateTime(2024, 6, 1));
  });

  test('rejects inconsistent known milestones', () {
    expect(
      () => GeographyMilestones.fromJson({
        'first_country': {
          'status': 'known',
          'destination': null,
          'date': '2024-06-01',
          'precision': 'day',
          'earliest_possible': '2024-06-01',
          'latest_possible': '2024-06-01',
        },
        'latest_new_country': {'status': 'unavailable'},
        'first_city': {'status': 'unavailable'},
        'latest_new_city': {'status': 'unavailable'},
      }),
      throwsFormatException,
    );
  });

  test('rejects unknown milestone statuses', () {
    expect(
      () => GeographicMilestone<CountryMilestoneDestination>.fromJson({
        'status': 'unexpected',
      }, parseDestination: CountryMilestoneDestination.fromJson),
      throwsFormatException,
    );
  });
}
