import 'personal_export_file.dart';

enum PersonalExportDeliveryResult { completed, dismissed }

/// Delivers an export document through the current platform.
///
/// Implementations must not retain the document after delivery
/// beyond what is required by the platform.
abstract interface class PersonalExportDelivery {
  Future<PersonalExportDeliveryResult> deliver(
    PersonalExportFile file, {
    required bool Function() isSessionCurrent,
  });
}
