import 'instance_settings.dart';
import 'instance_settings_update_request.dart';
import 'instance_settings_validator.dart';

/// Editable instance configuration.
///
/// Preserves raw form values while using normalized values for
/// validation, change detection and update requests.
class InstanceSettingsDraft {
  const InstanceSettingsDraft({
    required this.instanceName,
    required this.instanceDescription,
    required this.allowPublicRegistration,
  });

  final String instanceName;

  /// Raw editable description.
  ///
  /// An empty string represents an absent description in the form.
  final String instanceDescription;

  final bool allowPublicRegistration;

  /// Creates an editable draft from a server-confirmed snapshot.
  factory InstanceSettingsDraft.fromSettings(InstanceSettings settings) {
    return InstanceSettingsDraft(
      instanceName: settings.instanceName,
      instanceDescription: settings.instanceDescription ?? '',
      allowPublicRegistration: settings.allowPublicRegistration,
    );
  }

  String get normalizedName =>
      InstanceSettingsValidator.normalizeName(instanceName);

  String? get normalizedDescription =>
      InstanceSettingsValidator.normalizeDescription(instanceDescription);

  String? get nameError => InstanceSettingsValidator.validateName(instanceName);

  String? get descriptionError =>
      InstanceSettingsValidator.validateDescription(instanceDescription);

  bool get isValid => nameError == null && descriptionError == null;

  /// Whether normalized values differ from the confirmed snapshot.
  bool hasChanges(InstanceSettings original) {
    return normalizedName != original.instanceName ||
        normalizedDescription != original.instanceDescription ||
        allowPublicRegistration != original.allowPublicRegistration;
  }

  /// Whether the draft enables previously disabled public registration.
  bool enablesPublicRegistration(InstanceSettings original) {
    return !original.allowPublicRegistration && allowPublicRegistration;
  }

  /// Builds a partial update containing only changed values.
  ///
  /// Invalid drafts cannot produce update requests.
  InstanceSettingsUpdateRequest toUpdateRequest(InstanceSettings original) {
    if (!isValid) {
      throw StateError(
        'Cannot create an update request from invalid instance settings.',
      );
    }

    return InstanceSettingsUpdateRequest.fromChanges(
      original: original,
      instanceName: normalizedName,
      instanceDescription: normalizedDescription,
      allowPublicRegistration: allowPublicRegistration,
    );
  }

  InstanceSettingsDraft copyWith({
    String? instanceName,
    String? instanceDescription,
    bool? allowPublicRegistration,
  }) {
    return InstanceSettingsDraft(
      instanceName: instanceName ?? this.instanceName,
      instanceDescription: instanceDescription ?? this.instanceDescription,
      allowPublicRegistration:
          allowPublicRegistration ?? this.allowPublicRegistration,
    );
  }
}
