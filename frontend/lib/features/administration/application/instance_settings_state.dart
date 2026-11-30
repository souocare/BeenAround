import '../domain/administration_failure.dart';
import '../domain/instance_settings.dart';
import '../domain/instance_settings_draft.dart';
import '../domain/instance_settings_failure.dart';

enum InstanceSettingsPhase {
  initial,
  loading,
  ready,
  saving,
  loadFailure,
  saveFailure,
  unauthorized,
  forbidden,
}

/// Administrative instance configuration for the current session.
///
/// The confirmed snapshot and editable draft are kept separately.
/// Recoverable save failures preserve both.
///
/// Authorization failures must never retain administrative data.
class InstanceSettingsState {
  const InstanceSettingsState({
    this.phase = InstanceSettingsPhase.initial,
    this.settings,
    this.draft,
    this.administrationFailure,
    this.settingsFailure,
  });

  final InstanceSettingsPhase phase;

  /// Last complete server-confirmed configuration.
  final InstanceSettings? settings;

  /// Current editable form values.
  final InstanceSettingsDraft? draft;

  /// General administrative operation failure.
  final AdministrationFailure? administrationFailure;

  /// Instance settings-specific operation failure.
  final InstanceSettingsFailure? settingsFailure;

  bool get isLoading => phase == InstanceSettingsPhase.loading;

  bool get isSaving => phase == InstanceSettingsPhase.saving;

  bool get isBusy => isLoading || isSaving;

  bool get isReady => phase == InstanceSettingsPhase.ready;

  bool get hasLoadFailure => phase == InstanceSettingsPhase.loadFailure;

  bool get hasSaveFailure => phase == InstanceSettingsPhase.saveFailure;

  bool get isAccessDenied =>
      phase == InstanceSettingsPhase.unauthorized ||
      phase == InstanceSettingsPhase.forbidden;

  bool get hasSettings => settings != null && draft != null;

  bool get hasChanges {
    final original = settings;
    final edited = draft;

    if (original == null || edited == null) {
      return false;
    }

    return edited.hasChanges(original);
  }

  bool get isValid => draft?.isValid ?? false;

  /// Whether the administrator may edit the current draft.
  bool get canEdit => hasSettings && (isReady || hasSaveFailure);

  /// Whether the current draft may be submitted.
  bool get canSave => canEdit && hasChanges && isValid;

  /// Whether unsaved edits may be discarded.
  bool get canDiscard => canEdit && hasChanges;

  /// Whether saving would enable public account registration.
  bool get requiresRegistrationConfirmation {
    final original = settings;
    final edited = draft;

    if (original == null || edited == null) {
      return false;
    }

    return edited.enablesPublicRegistration(original);
  }
}
