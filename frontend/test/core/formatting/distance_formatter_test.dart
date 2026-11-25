import 'package:beenaround/core/formatting/distance_formatter.dart';
import 'package:beenaround/features/preferences/domain/user_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DistanceFormatter', () {
    test('formats kilometers without decimals', () {
      expect(
        DistanceFormatter.format(12500, unit: DistanceUnit.km),
        '12,500 km',
      );
    });

    test('converts kilometers to miles', () {
      expect(
        DistanceFormatter.format(12500, unit: DistanceUnit.mi),
        '7,767 mi',
      );
    });

    test('formats decimal distances in kilometers', () {
      expect(
        DistanceFormatter.format(42.5, unit: DistanceUnit.km, decimalPlaces: 1),
        '42.5 km',
      );
    });

    test('formats decimal distances in miles', () {
      expect(
        DistanceFormatter.format(42.5, unit: DistanceUnit.mi, decimalPlaces: 1),
        '26.4 mi',
      );
    });

    test('adds thousands separators', () {
      expect(
        DistanceFormatter.format(1234567, unit: DistanceUnit.km),
        '1,234,567 km',
      );
    });

    test('formats zero correctly', () {
      expect(DistanceFormatter.format(0, unit: DistanceUnit.km), '0 km');

      expect(DistanceFormatter.format(0, unit: DistanceUnit.mi), '0 mi');
    });

    test('rounds to the requested number of decimals', () {
      expect(
        DistanceFormatter.format(
          1234.567,
          unit: DistanceUnit.km,
          decimalPlaces: 2,
        ),
        '1,234.57 km',
      );
    });

    test('rejects negative distances', () {
      expect(
        () => DistanceFormatter.format(-10, unit: DistanceUnit.km),
        throwsArgumentError,
      );
    });

    test('rejects non-finite distances', () {
      expect(
        () => DistanceFormatter.format(double.nan, unit: DistanceUnit.km),
        throwsArgumentError,
      );

      expect(
        () => DistanceFormatter.format(double.infinity, unit: DistanceUnit.mi),
        throwsArgumentError,
      );
    });

    test('rejects unsupported decimal precision', () {
      expect(
        () => DistanceFormatter.format(
          100,
          unit: DistanceUnit.km,
          decimalPlaces: -1,
        ),
        throwsRangeError,
      );

      expect(
        () => DistanceFormatter.format(
          100,
          unit: DistanceUnit.km,
          decimalPlaces: 7,
        ),
        throwsRangeError,
      );
    });
  });
}
