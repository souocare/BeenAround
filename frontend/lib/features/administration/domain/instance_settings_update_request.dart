import 'instance_settings.dart';

/// Partial update of persistent instance settings.
///
/// Null names and registration policies represent omitted fields.
///
/// The nullable description requires an explicit inclusion flag to
/// distinguish an omitted field from a request to remove its value.
class InstanceSettingsUpdateRequest {
  const InstanceSettingsUpdateRequest({
    this.instanceName,
    this.instanceDescription,
    this.includeInstanceDescription = false,
    this.allowPublicRegistration,
  }) : assert(
         includeInstanceDescription || instanceDescription == null,
         'A description value requires explicit inclusion.',
       );

  final String? instanceName;
  final String? instanceDescription;
  final bool includeInstanceDescription;
  final bool? allowPublicRegistration;

  /// Whether this request contains any changes.
  bool get isEmpty =>
      instanceName == null &&
      !includeInstanceDescription &&
      allowPublicRegistration == null;

  bool get isNotEmpty => !isEmpty;

  /// Build a partial update by comparing edited values with the
  /// original server-confirmed configuration.
  ///
  /// Values must already be normalized and validated by the caller.
  factory InstanceSettingsUpdateRequest.fromChanges({
    required InstanceSettings original,
    required String instanceName,
    required String? instanceDescription,
    required bool allowPublicRegistration,
  }) {
    final descriptionChanged =
        instanceDescription != original.instanceDescription;

    return InstanceSettingsUpdateRequest(
      instanceName: instanceName != original.instanceName ? instanceName : null,
      instanceDescription: descriptionChanged ? instanceDescription : null,
      includeInstanceDescription: descriptionChanged,
      allowPublicRegistration:
          allowPublicRegistration != original.allowPublicRegistration
          ? allowPublicRegistration
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (instanceName != null) 'instance_name': instanceName,
      if (includeInstanceDescription)
        'instance_description': instanceDescription,
      if (allowPublicRegistration != null)
        'allow_public_registration': allowPublicRegistration,
    };
  }
}
