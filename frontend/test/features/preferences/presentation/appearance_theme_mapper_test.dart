import 'package:beenaround/features/preferences/domain/user_preferences.dart';
import 'package:beenaround/features/preferences/presentation/appearance_theme_mapper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppearanceThemeMapper', () {
    test('maps dark appearance', () {
      expect(AppearancePreference.dark.toThemeMode(), ThemeMode.dark);
    });

    test('maps light appearance', () {
      expect(AppearancePreference.light.toThemeMode(), ThemeMode.light);
    });

    test('maps system appearance', () {
      expect(AppearancePreference.system.toThemeMode(), ThemeMode.system);
    });
  });
}
