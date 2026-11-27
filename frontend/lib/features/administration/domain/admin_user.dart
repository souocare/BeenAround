/// Administrative representation of a BeenAround user account.
///
/// Does not contain password hashes, authentication credentials,
/// travel history, or private session information.
class AdminUser {
  const AdminUser({
    required this.id,
    required this.username,
    required this.email,
    required this.displayName,
    required this.isActive,
    required this.isAdmin,
    required this.createdAt,
  });

  final String id;
  final String username;
  final String? email;
  final String? displayName;

  final bool isActive;
  final bool isAdmin;

  final DateTime createdAt;

  String get preferredName {
    final name = displayName?.trim();

    if (name != null && name.isNotEmpty) {
      return name;
    }

    return username;
  }

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final username = json['username'];
    final email = json['email'];
    final displayName = json['display_name'];
    final isActive = json['is_active'];
    final isAdmin = json['is_admin'];
    final createdAt = json['created_at'];

    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Invalid administrator user ID.');
    }

    if (username is! String || username.trim().isEmpty) {
      throw const FormatException('Invalid administrator username.');
    }

    if (email != null && email is! String) {
      throw const FormatException('Invalid administrator user email.');
    }

    if (displayName != null && displayName is! String) {
      throw const FormatException('Invalid administrator display name.');
    }

    if (isActive is! bool || isAdmin is! bool) {
      throw const FormatException('Invalid administrator user status.');
    }

    if (createdAt is! String) {
      throw const FormatException('Invalid administrator creation date.');
    }

    final parsedCreatedAt = DateTime.tryParse(createdAt);

    if (parsedCreatedAt == null) {
      throw const FormatException('Invalid administrator creation date.');
    }

    return AdminUser(
      id: id,
      username: username,
      email: email,
      displayName: displayName,
      isActive: isActive,
      isAdmin: isAdmin,
      createdAt: parsedCreatedAt,
    );
  }
}
