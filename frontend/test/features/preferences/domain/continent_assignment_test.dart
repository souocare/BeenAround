import 'package:beenaround/features/preferences/domain/continent_assignment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> validJson() => {
    'country_code': 'TR',
    'country_name': 'Türkiye',
    'default_continent': 'Asia',
    'effective_continent': 'Europe',
    'allowed_continents': ['Asia', 'Europe'],
    'is_overridden': true,
  };

  group('ContinentAssignment', () {
    test('parses a valid override', () {
      final assignment = ContinentAssignment.fromJson(validJson());

      expect(assignment.countryCode, 'TR');
      expect(assignment.countryName, 'Türkiye');
      expect(assignment.defaultContinent, 'Asia');
      expect(assignment.effectiveContinent, 'Europe');
      expect(assignment.allowedContinents, ['Asia', 'Europe']);
      expect(assignment.isOverridden, isTrue);
    });

    test('rejects missing required fields', () {
      final json = validJson()..remove('country_name');

      expect(() => ContinentAssignment.fromJson(json), throwsFormatException);
    });

    test('rejects invalid continent options', () {
      final json = validJson()..['allowed_continents'] = ['Africa', 'Oceania'];

      expect(() => ContinentAssignment.fromJson(json), throwsFormatException);
    });

    test('rejects inconsistent override flag', () {
      final json = validJson()..['is_overridden'] = false;

      expect(() => ContinentAssignment.fromJson(json), throwsFormatException);
    });

    test('allowed continents cannot be modified', () {
      final assignment = ContinentAssignment.fromJson(validJson());

      expect(
        () => assignment.allowedContinents.add('Africa'),
        throwsUnsupportedError,
      );
    });

    test('supports value equality', () {
      final first = ContinentAssignment.fromJson(validJson());
      final second = ContinentAssignment.fromJson(validJson());

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });
  });
}
