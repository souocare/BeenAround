import 'admin_users_page.dart';
import 'admin_user.dart';
import 'admin_user_create_request.dart';

/// Administrative operations for managing BeenAround user accounts.
///
/// The backend is authoritative for account visibility and permissions.
abstract interface class UserManagementRepository {
  Future<AdminUsersPage> getUsers({
    String? search,
    bool? isActive,
    bool? isAdmin,
    int limit = 25,
    int offset = 0,
  });

  /// Creates a new account through the administrative API.
  ///
  /// The backend enforces uniqueness, password policy and authorization.
  Future<AdminUser> createUser(AdminUserCreateRequest request);
}
