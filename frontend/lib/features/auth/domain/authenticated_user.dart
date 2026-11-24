class AuthenticatedUser {
  const AuthenticatedUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.isAdmin,
  });

  final String id;
  final String username;
  final String? displayName;
  final bool isAdmin;

  /// Name displayed throughout the application.
  ///
  /// Falls back to the username when no display name is configured.
  String get effectiveDisplayName {
    final normalized = displayName?.trim();

    if (normalized == null || normalized.isEmpty) {
      return username;
    }

    return normalized;
  }

  factory AuthenticatedUser.fromJson(Map<String, dynamic> json) {
    return AuthenticatedUser(
      id: json['id'] as String,
      username: json['username'] as String,
      displayName: json['display_name'] as String?,
      isAdmin: json['is_admin'] as bool,
    );
  }
}
