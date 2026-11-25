import 'package:flutter/material.dart';

import '../domain/user_preferences.dart';

extension AppearanceThemeMapper on AppearancePreference {
  ThemeMode toThemeMode() {
    return switch (this) {
      AppearancePreference.dark => ThemeMode.dark,
      AppearancePreference.light => ThemeMode.light,
      AppearancePreference.system => ThemeMode.system,
    };
  }
}
