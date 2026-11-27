import 'admin_session_revocation.dart';
import 'admin_user.dart';

/// Administrative mutations affecting existing user accounts.
///
/// The backend is authoritative for authorization, account
/// invariants and session revocation.
abstract interface class AdminUserActionsRepository {
  /// Activates or deactivates another account.
  ///
  /// Returns the server-confirmed updated account.
  Future<AdminUser> setUserActive({
    required String userId,
    required bool isActive,
  });

  /// Grants or removes administrator privileges.
  ///
  /// Returns the server-confirmed updated account.
  Future<AdminUser> setUserAdmin({
    required String userId,
    required bool isAdmin,
  });

  /// Replaces another user's password.
  ///
  /// The backend also revokes the target user's sessions.
  ///
  /// The password must never be logged or persisted locally.
  Future<void> resetUserPassword({
    required String userId,
    required String newPassword,
  });

  /// Revokes all authentication sessions belonging to another user.
  Future<AdminSessionRevocation> revokeUserSessions({required String userId});
}
