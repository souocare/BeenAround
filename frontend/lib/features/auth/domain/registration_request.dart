/// Data required to create an account through public registration.
///
/// Password confirmation is a presentation concern and must never
/// be included in the API request.
class RegistrationRequest {
  const RegistrationRequest({
    required this.username,
    required this.password,
    this.email,
    this.displayName,
  });

  final String username;
  final String password;
  final String? email;
  final String? displayName;

  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'password': password,
      if (email != null) 'email': email,
      if (displayName != null) 'display_name': displayName,
    };
  }
}
