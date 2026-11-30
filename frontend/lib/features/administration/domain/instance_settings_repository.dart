import 'instance_settings.dart';
import 'instance_settings_update_request.dart';

/// Administrative access to persistent instance-wide configuration.
///
/// All operations require an authenticated administrator.
///
/// The backend is authoritative for authorization, validation and
/// persistence.
abstract interface class InstanceSettingsRepository {
  /// Returns the current persisted instance configuration.
  Future<InstanceSettings> getSettings();

  /// Applies a partial configuration update.
  ///
  /// Returns the complete server-confirmed configuration after the update.
  Future<InstanceSettings> updateSettings(
    InstanceSettingsUpdateRequest request,
  );
}
