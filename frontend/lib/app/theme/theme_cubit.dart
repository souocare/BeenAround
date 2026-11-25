import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'theme_preference_repository.dart';

class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit({required this._repository}) : super(ThemeMode.dark);

  final ThemePreferenceRepository _repository;

  ThemeMode _localMode = ThemeMode.dark;

  ThemeMode? _authenticatedMode;

  Object? _authenticatedOwner;

  int _generation = 0;

  Future<void> _pendingSave = Future<void>.value();

  /// The appearance stored locally on this device.
  ThemeMode get localMode => _localMode;

  /// Whether an authenticated session currently controls appearance.
  bool get hasAuthenticatedTheme => _authenticatedOwner != null;

  /// Loads the local appearance without overriding an authenticated theme.
  Future<void> initialize() async {
    final generation = ++_generation;

    try {
      final mode = await _repository.load();

      if (isClosed || generation != _generation) {
        return;
      }

      _localMode = mode;
      _emitEffectiveMode();
    } catch (_) {
      // Keep Dark Mode when local preferences cannot be loaded.
    }
  }

  /// Changes the local appearance and persists it on this device.
  ///
  /// Authenticated appearance changes must use PreferencesCubit instead.
  Future<void> setThemeMode(ThemeMode mode) {
    if (isClosed) {
      return Future<void>.value();
    }

    ++_generation;

    _localMode = mode;
    _emitEffectiveMode();

    final save = _pendingSave.then((_) async {
      try {
        await _repository.save(mode);
      } catch (_) {
        // Keep the selected local appearance for this session.
      }
    });

    _pendingSave = save;

    return save;
  }

  /// Applies an authenticated appearance without changing local storage.
  ///
  /// The owner identifies the authenticated widget session.
  void applyAuthenticatedTheme({
    required Object owner,
    required ThemeMode mode,
  }) {
    if (isClosed) return;

    _authenticatedOwner = owner;
    _authenticatedMode = mode;

    _emitEffectiveMode();
  }

  /// Removes the authenticated appearance only if its owner still matches.
  ///
  /// An old session must never clear a newer session's appearance.
  void clearAuthenticatedTheme({required Object owner}) {
    if (isClosed || !identical(_authenticatedOwner, owner)) {
      return;
    }

    _authenticatedOwner = null;
    _authenticatedMode = null;

    _emitEffectiveMode();
  }

  void _emitEffectiveMode() {
    if (isClosed) return;

    final effectiveMode = _authenticatedMode ?? _localMode;

    if (state != effectiveMode) {
      emit(effectiveMode);
    }
  }
}
