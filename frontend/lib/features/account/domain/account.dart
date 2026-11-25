class Account {
  const Account({
    required this.id,
    required this.username,
    required this.displayName,
    required this.email,
    required this.isAdmin,
  });

  final String id;
  final String username;
  final String? displayName;
  final String? email;
  final bool isAdmin;

  String get effectiveDisplayName {
    final normalized = displayName?.trim();

    if (normalized == null || normalized.isEmpty) {
      return username;
    }

    return normalized;
  }

  factory Account.fromJson(Map<String, dynamic> json) {
    return Account(
      id: json['id'] as String,
      username: json['username'] as String,
      displayName: json['display_name'] as String?,
      email: json['email'] as String?,
      isAdmin: json['is_admin'] as bool,
    );
  }
}
