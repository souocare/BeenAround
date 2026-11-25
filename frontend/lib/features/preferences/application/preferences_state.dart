import '../domain/preferences_failure.dart';
import '../domain/user_preferences.dart';

enum PreferencesPhase { initial, loading, ready, failure }

class PreferencesState {
  const PreferencesState({
    this.phase = PreferencesPhase.initial,
    this.preferences,
    this.failure,
    this.isSaving = false,
    this.actionFailure,
  });

  final PreferencesPhase phase;

  /// Last preferences confirmed by the backend.
  ///
  /// Null until preferences have been loaded successfully.
  final UserPreferences? preferences;

  /// Failure while loading preferences.
  final PreferencesFailure? failure;

  /// Whether an update request is in progress.
  final bool isSaving;

  /// Failure from an update operation.
  final PreferencesFailure? actionFailure;

  bool get isLoading => phase == PreferencesPhase.loading;

  bool get isReady => phase == PreferencesPhase.ready;

  bool get hasError => phase == PreferencesPhase.failure;

  bool get hasPreferences => preferences != null;

  PreferencesState copyWith({
    PreferencesPhase? phase,
    UserPreferences? preferences,
    PreferencesFailure? failure,
    bool? isSaving,
    PreferencesFailure? actionFailure,
  }) {
    return PreferencesState(
      phase: phase ?? this.phase,
      preferences: preferences ?? this.preferences,
      failure: failure,
      isSaving: isSaving ?? this.isSaving,
      actionFailure: actionFailure,
    );
  }
}
