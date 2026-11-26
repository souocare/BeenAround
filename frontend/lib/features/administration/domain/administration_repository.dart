import 'admin_overview.dart';

abstract interface class AdministrationRepository {
  /// Returns aggregate information about the current installation.
  ///
  /// Requires an authenticated administrator.
  Future<AdminOverview> getOverview();
}
