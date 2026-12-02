import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';
import '../domain/preferences_failure.dart';
import '../domain/preferences_repository.dart';
import '../domain/user_preferences.dart';
import 'preferences_state.dart';

class PreferencesCubit extends Cubit<PreferencesState> {
  PreferencesCubit({
    required PreferencesRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _observedSessionGeneration = authCubit.sessionGeneration,
       super(const PreferencesState()) {
    _authSubscription = _authCubit.stream.listen(_onAuthStateChanged);
  }

  final PreferencesRepository _repository;
  final AuthCubit _authCubit;

  late final StreamSubscription<AuthState> _authSubscription;

  int _observedSessionGeneration;

  int _requestGeneration = 0;

  bool _operationInProgress = false;

  void _onAuthStateChanged(AuthState authState) {
    if (isClosed) return;

    final currentGeneration = _authCubit.sessionGeneration;

    if (currentGeneration != _observedSessionGeneration) {
      _observedSessionGeneration = currentGeneration;

      // Authentication generations must never share preferences.
      clear();
      return;
    }

    if (!authState.isAuthenticated || authState.user == null) {
      clear();
    }
  }

  bool _hasValidAuthentication() {
    if (isClosed) return false;

    final authState = _authCubit.state;
    final currentGeneration = _authCubit.sessionGeneration;

    if (currentGeneration != _observedSessionGeneration ||
        !authState.isAuthenticated ||
        authState.user == null) {
      _observedSessionGeneration = currentGeneration;
      clear();
      return false;
    }

    return true;
  }

  bool _isCurrent({
    required int requestGeneration,
    required int sessionGeneration,
    required String userId,
  }) {
    if (isClosed || requestGeneration != _requestGeneration) {
      return false;
    }

    if (_authCubit.sessionGeneration != sessionGeneration) {
      return false;
    }

    final authState = _authCubit.state;

    return authState.isAuthenticated &&
        authState.user != null &&
        authState.user!.id == userId;
  }

  /// Clears authenticated preferences and invalidates pending operations.
  void clear() {
    if (isClosed) return;

    ++_requestGeneration;

    _operationInProgress = false;

    emit(const PreferencesState());
  }

  /// Loads the authenticated user's preferences.
  /// Loads the authenticated user's preferences.
  ///
  /// A forced reload supersedes an earlier read operation without
  /// interrupting an active preference update.
  Future<void> loadPreferences({bool force = false}) async {
    if (!_hasValidAuthentication()) {
      return;
    }

    if (_operationInProgress && (!force || state.isSaving)) {
      return;
    }

    final userId = _authCubit.state.user!.id;

    final requestGeneration = ++_requestGeneration;
    final sessionGeneration = _authCubit.sessionGeneration;

    _operationInProgress = true;

    emit(
      PreferencesState(
        phase: PreferencesPhase.loading,
        preferences: state.preferences,
      ),
    );

    try {
      final preferences = await _repository.getPreferences();

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        PreferencesState(
          phase: PreferencesPhase.ready,
          preferences: preferences,
        ),
      );
    } on PreferencesException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        PreferencesState(
          phase: PreferencesPhase.failure,
          preferences: state.preferences,
          failure: error.failure,
        ),
      );
    } catch (_) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        PreferencesState(
          phase: PreferencesPhase.failure,
          preferences: state.preferences,
          failure: PreferencesFailure.unexpected,
        ),
      );
    } finally {
      if (requestGeneration == _requestGeneration) {
        _operationInProgress = false;
      }
    }
  }

  /// Updates the authenticated user's appearance preference.
  Future<void> updateAppearance(AppearancePreference appearance) {
    return _updatePreferences(appearance: appearance);
  }

  /// Updates the authenticated user's distance unit.
  Future<void> updateDistanceUnit(DistanceUnit distanceUnit) {
    return _updatePreferences(distanceUnit: distanceUnit);
  }

  /// Updates the authenticated user's country counting system.
  Future<void> updateCountryCountingSystem(
    CountryCountingSystem countryCountingSystem,
  ) {
    return _updatePreferences(countryCountingSystem: countryCountingSystem);
  }

  /// Updates the authenticated user's language preference.
  Future<void> updateLanguage(LanguagePreference language) {
    return _updatePreferences(language: language);
  }

  Future<void> _updatePreferences({
    AppearancePreference? appearance,
    LanguagePreference? language,
    DistanceUnit? distanceUnit,
    CountryCountingSystem? countryCountingSystem,
  }) async {
    if (!_hasValidAuthentication() ||
        _operationInProgress ||
        state.phase != PreferencesPhase.ready ||
        state.preferences == null) {
      return;
    }

    final currentPreferences = state.preferences!;

    // Avoid unnecessary network requests for unchanged values.
    if ((appearance == null || appearance == currentPreferences.appearance) &&
        (language == null || language == currentPreferences.language) &&
        (distanceUnit == null ||
            distanceUnit == currentPreferences.distanceUnit) &&
        (countryCountingSystem == null ||
            countryCountingSystem ==
                currentPreferences.countryCountingSystem)) {
      return;
    }

    final userId = _authCubit.state.user!.id;

    final requestGeneration = ++_requestGeneration;
    final sessionGeneration = _authCubit.sessionGeneration;

    _operationInProgress = true;

    emit(
      PreferencesState(
        phase: PreferencesPhase.ready,
        preferences: currentPreferences,
        isSaving: true,
      ),
    );

    try {
      final updated = await _repository.updatePreferences(
        appearance: appearance,
        language: language,
        distanceUnit: distanceUnit,
        countryCountingSystem: countryCountingSystem,
      );

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      // Always use the complete server-confirmed response.
      emit(
        PreferencesState(phase: PreferencesPhase.ready, preferences: updated),
      );
    } on PreferencesException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        PreferencesState(
          phase: PreferencesPhase.ready,
          preferences: currentPreferences,
          actionFailure: error.failure,
        ),
      );
    } catch (_) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        PreferencesState(
          phase: PreferencesPhase.ready,
          preferences: currentPreferences,
          actionFailure: PreferencesFailure.unexpected,
        ),
      );
    } finally {
      if (requestGeneration == _requestGeneration) {
        _operationInProgress = false;
      }
    }
  }

  @override
  Future<void> close() async {
    ++_requestGeneration;

    final cancelSubscription = _authSubscription.cancel();

    await super.close();

    await cancelSubscription;
  }
}
