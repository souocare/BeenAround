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
      );

      const second = UserPreferences(
        appearance: AppearancePreference.light,
        language: LanguagePreference.en,
        distanceUnit: DistanceUnit.mi,
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });

    test('different preferences are not equal', () {
      final first = UserPreferences.defaults;

      final second = first.copyWith(appearance: AppearancePreference.light);

      expect(first, isNot(second));
    });
  });
}
