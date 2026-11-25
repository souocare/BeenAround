import '../domain/account_repository.dart';

enum ChangePasswordPhase { initial, submitting, success, failure }

class ChangePasswordState {
  const ChangePasswordState({
    this.phase = ChangePasswordPhase.initial,
    this.failure,
  });

  final ChangePasswordPhase phase;
  final AccountFailure? failure;

  bool get isSubmitting => phase == ChangePasswordPhase.submitting;

  bool get isSuccess => phase == ChangePasswordPhase.success;

  bool get hasError => phase == ChangePasswordPhase.failure;
}
