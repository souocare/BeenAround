/// Public representation of a successfully registered account.
///
/// Registration does not establish an authenticated session.
class RegistrationResult {
  const RegistrationResult({
    required this.id,
    required this.username,
    required this.displayName,
  });

  final String id;
  final String username;
  final String? displayName;

  factory RegistrationResult.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final username = json['username'];
    final displayName = json['display_name'];

    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Invalid registered account identifier.');
    }

    if (username is! String || username.trim().isEmpty) {
      throw const FormatException('Invalid registered username.');
    }

    if (!json.containsKey('display_name') ||
        (displayName != null && displayName is! String)) {
      throw const FormatException('Invalid registered display name.');
    }

    return RegistrationResult(
      id: id,
      username: username,
      displayName: displayName as String?,
    );
  }
}
