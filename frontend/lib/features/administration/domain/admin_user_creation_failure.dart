/// Failures specific to administrative account creation.
///
/// General authentication and network failures continue to use
/// AdministrationException.
enum AdminUserCreationFailure { conflict, validation }

class AdminUserCreationException implements Exception {
  const AdminUserCreationException(this.failure);

  final AdminUserCreationFailure failure;
}
