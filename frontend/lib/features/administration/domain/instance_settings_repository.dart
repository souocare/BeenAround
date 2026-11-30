import 'instance_settings.dart';
import 'instance_settings_update_request.dart';

/// Administrative operations for managing instance-wide settings.
///
/// The backend is authoritative for authorization, validation and
/// persistence of instance settings.
abstract interface class InstanceSettingsRepository {
  /// Returns the current persisted instance settings.
  ///
  /// Requires an authenticated administrator.
  Future<InstanceSettings> getSettings();

  /// Updates the supplied instance settings fields.
  ///
  /// Omitted fields remain unchanged.
  ///
  /// Returns the complete server-confirmed settings snapshot.
  Future<InstanceSettings> updateSettings(
    InstanceSettingsUpdateRequest request,
  );
}
