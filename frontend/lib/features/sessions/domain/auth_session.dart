enum AuthSessionType {
  web,
  mobile;

  static AuthSessionType fromJson(String value) {
    return switch (value) {
      'web' => AuthSessionType.web,
      'mobile' => AuthSessionType.mobile,
      _ => throw FormatException('Unknown authentication session type: $value'),
    };
  }
}

class AuthSession {
  const AuthSession({
    required this.id,
    required this.type,
    required this.createdAt,
    required this.lastUsedAt,
    required this.expiresAt,
    required this.isCurrent,
  });

  final String id;
  final AuthSessionType type;

  final DateTime createdAt;
  final DateTime? lastUsedAt;
  final DateTime expiresAt;

  final bool isCurrent;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      id: json['id'] as String,
      type: AuthSessionType.fromJson(json['session_type'] as String),
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      lastUsedAt: switch (json['last_used_at']) {
        final String value => DateTime.parse(value).toUtc(),
        null => null,
        _ => throw const FormatException('Invalid last_used_at value.'),
      },
      expiresAt: DateTime.parse(json['expires_at'] as String).toUtc(),
      isCurrent: json['is_current'] as bool,
    );
  }
}
