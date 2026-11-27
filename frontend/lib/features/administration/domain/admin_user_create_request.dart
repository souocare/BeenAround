/// Data required to create a BeenAround user administratively.
///
/// Passwords must never be logged, persisted locally, or included
/// in application state after a successful operation.
class AdminUserCreateRequest {
  const AdminUserCreateRequest({
    required this.username,
    required this.password,
    this.email,
    this.displayName,
    this.isActive = true,
    this.isAdmin = false,
  });

  final String username;
  final String password;

  final String? email;
  final String? displayName;

  final bool isActive;
  final bool isAdmin;

  Map<String, dynamic> toJson() {
    final normalizedUsername = username.trim().toLowerCase();
    final normalizedEmail = email?.trim().toLowerCase();
    final normalizedDisplayName = displayName?.trim();

    return {
      'username': normalizedUsername,
      'email': normalizedEmail == null || normalizedEmail.isEmpty
          ? null
          : normalizedEmail,
      'display_name':
          normalizedDisplayName == null || normalizedDisplayName.isEmpty
          ? null
          : normalizedDisplayName,
      'password': password,
      'is_active': isActive,
      'is_admin': isAdmin,
    };
  }
}
