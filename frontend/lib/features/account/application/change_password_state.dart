import '../domain/account_repository.dart';

enum ChangePasswordPhase { initial, submitting, success, failure }

class ChangePasswordState {
  const ChangePasswordState({
    this.phase = ChangePasswordPhase.initial,
    this.failure,
    this.resetRevision = 0,
  });

  final ChangePasswordPhase phase;
  final AccountFailure? failure;

  /// Changes whenever the form must discard its local credentials.
  ///
  /// No passwords or other sensitive values are stored in this state.
  final int resetRevision;

  bool get isSubmitting => phase == ChangePasswordPhase.submitting;

  bool get isSuccess => phase == ChangePasswordPhase.success;

  bool get hasError => phase == ChangePasswordPhase.failure;
}
