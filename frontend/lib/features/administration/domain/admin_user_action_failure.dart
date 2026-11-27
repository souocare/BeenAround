/// Domain-level failures specific to administrative user actions.
///
/// Authentication, authorization, network and unexpected failures
/// continue to use AdministrationException.
enum AdminUserActionFailure { notFound, conflict, validation }

class AdminUserActionException implements Exception {
  const AdminUserActionException(this.failure);

  final AdminUserActionFailure failure;
}
