import 'admin_users_page.dart';

/// Administrative operations for managing BeenAround user accounts.
///
/// The backend is authoritative for account visibility and permissions.
abstract interface class UserManagementRepository {
  /// Returns a server-filtered and paginated list of user accounts.
  ///
  /// Requires an authenticated administrator.
  Future<AdminUsersPage> getUsers({
    String? search,
    bool? isActive,
    bool? isAdmin,
    int limit = 25,
    int offset = 0,
  });
}
