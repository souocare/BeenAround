/// Failures specific to instance configuration operations.
enum InstanceSettingsFailure { validation }

/// An instance configuration operation rejected by the backend.
class InstanceSettingsException implements Exception {
  const InstanceSettingsException(this.failure);

  final InstanceSettingsFailure failure;
}
