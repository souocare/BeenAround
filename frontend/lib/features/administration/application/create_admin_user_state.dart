import '../domain/admin_user.dart';
import '../domain/admin_user_creation_failure.dart';
import '../domain/administration_failure.dart';

enum CreateAdminUserPhase {
  initial,
  submitting,
  success,
  conflict,
  validation,
  failure,
  unauthorized,
  forbidden,
}

/// State of an administrative user creation operation.
///
/// Passwords and request payloads must never be stored in this state.
class CreateAdminUserState {
  const CreateAdminUserState({
    this.phase = CreateAdminUserPhase.initial,
    this.createdUser,
    this.creationFailure,
    this.administrationFailure,
  });

  final CreateAdminUserPhase phase;

  /// Server-confirmed account created by the current administrator.
  ///
  /// Available only after a successful operation.
  final AdminUser? createdUser;

  final AdminUserCreationFailure? creationFailure;

  final AdministrationFailure? administrationFailure;

  bool get isSubmitting => phase == CreateAdminUserPhase.submitting;

  bool get isSuccess =>
      phase == CreateAdminUserPhase.success && createdUser != null;

  bool get isAccessDenied =>
      phase == CreateAdminUserPhase.unauthorized ||
      phase == CreateAdminUserPhase.forbidden;

  bool get canSubmit => !isSubmitting && !isSuccess && !isAccessDenied;
}
