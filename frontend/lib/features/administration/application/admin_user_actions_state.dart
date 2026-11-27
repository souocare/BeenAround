import '../domain/admin_user.dart';
import '../domain/admin_user_action_failure.dart';
import '../domain/administration_failure.dart';

enum AdminUserActionsPhase {
  initial,
  ready,
  submitting,
  success,
  failure,
  unauthorized,
  forbidden,
}

enum AdminUserAction {
  changeActiveStatus,
  changeAdminStatus,
  resetPassword,
  revokeSessions,
}

/// State of administrative operations affecting one selected account.
///
/// All account data is scoped to the current administrator session.
/// Passwords and mutation request payloads are never stored here.
class AdminUserActionsState {
  const AdminUserActionsState({
    this.phase = AdminUserActionsPhase.initial,
    this.user,
    this.action,
    this.actionFailure,
    this.administrationFailure,
    this.revokedCount,
  });

  final AdminUserActionsPhase phase;

  /// Last server-confirmed representation of the selected account.
  final AdminUser? user;

  /// Operation currently running or most recently completed.
  final AdminUserAction? action;

  final AdminUserActionFailure? actionFailure;
  final AdministrationFailure? administrationFailure;

  /// Available after a successful session revocation.
  final int? revokedCount;

  bool get isSubmitting => phase == AdminUserActionsPhase.submitting;

  bool get isSuccess => phase == AdminUserActionsPhase.success;

  bool get isAccessDenied =>
      phase == AdminUserActionsPhase.unauthorized ||
      phase == AdminUserActionsPhase.forbidden;

  bool get canSubmit =>
      user != null &&
      !isSubmitting &&
      !isAccessDenied &&
      phase != AdminUserActionsPhase.initial;

  bool get hasError => phase == AdminUserActionsPhase.failure || isAccessDenied;
}
