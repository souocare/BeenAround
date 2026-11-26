import 'package:beenaround/features/preferences/domain/user_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserPreferences', () {
    test('has the expected defaults', () {
      expect(UserPreferences.defaults.appearance, AppearancePreference.dark);

      expect(UserPreferences.defaults.language, LanguagePreference.en);

      expect(UserPreferences.defaults.distanceUnit, DistanceUnit.km);
    });

    test('parses a valid backend response', () {
      final preferences = UserPreferences.fromJson({
        'appearance': 'system',
        'language': 'en',
        'distance_unit': 'mi',
        'country_counting_system': 'un197',
      });

      expect(preferences.appearance, AppearancePreference.system);
      expect(preferences.language, LanguagePreference.en);
      expect(preferences.distanceUnit, DistanceUnit.mi);
    });

    test('rejects missing fields', () {
      expect(
        () =>
            UserPreferences.fromJson({'appearance': 'dark', 'language': 'en'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects unknown appearance values', () {
      expect(
        () => UserPreferences.fromJson({
          'appearance': 'automatic',
          'language': 'en',
          'distance_unit': 'km',
        }),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects unknown language values', () {
      expect(
        () => UserPreferences.fromJson({
          'appearance': 'dark',
          'language': 'pt',
          'distance_unit': 'km',
        }),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects unknown distance units', () {
      expect(
        () => UserPreferences.fromJson({
          'appearance': 'dark',
          'language': 'en',
          'distance_unit': 'miles',
        }),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('copyWith preserves omitted values', () {
      final original = UserPreferences.defaults;

      final updated = original.copyWith(distanceUnit: DistanceUnit.mi);

      expect(updated.appearance, AppearancePreference.dark);
      expect(updated.language, LanguagePreference.en);
      expect(updated.distanceUnit, DistanceUnit.mi);

      expect(original.distanceUnit, DistanceUnit.km);
    });

    test('supports value equality', () {
      const first = UserPreferences(
        appearance: AppearancePreference.light,
        language: LanguagePreference.en,
        distanceUnit: DistanceUnit.mi,
        countryCountingSystem: CountryCountingSystem.un195,
      );

      const second = UserPreferences(
        appearance: AppearancePreference.light,
        language: LanguagePreference.en,
        distanceUnit: DistanceUnit.mi,
        countryCountingSystem: CountryCountingSystem.un195,
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });

    test('different preferences are not equal', () {
      final first = UserPreferences.defaults;

      final second = first.copyWith(appearance: AppearancePreference.light);

      expect(first, isNot(second));
    });
    test('supports all country counting systems', () {
      final expected = {
        'un195': CountryCountingSystem.un195,
        'un197': CountryCountingSystem.un197,
        'all_territories': CountryCountingSystem.allTerritories,
      };

      for (final entry in expected.entries) {
        expect(CountryCountingSystem.fromApiValue(entry.key), entry.value);

        expect(entry.value.apiValue, entry.key);
      }
    });
    test('rejects unknown country counting systems', () {
      expect(
        () => CountryCountingSystem.fromApiValue('iso249'),
        throwsFormatException,
      );
    });
    test('rejects missing country counting system', () {
      expect(
        () => UserPreferences.fromJson({
          'appearance': 'dark',
          'language': 'en',
          'distance_unit': 'km',
        }),
        throwsFormatException,
      );
    });
    test('copyWith updates country counting system only', () {
      final original = UserPreferences.defaults;

      final updated = original.copyWith(
        countryCountingSystem: CountryCountingSystem.allTerritories,
      );

      expect(
        updated.countryCountingSystem,
        CountryCountingSystem.allTerritories,
      );

      expect(updated.appearance, original.appearance);
      expect(updated.language, original.language);
      expect(updated.distanceUnit, original.distanceUnit);

      expect(original.countryCountingSystem, CountryCountingSystem.un195);
    });
  });
}
