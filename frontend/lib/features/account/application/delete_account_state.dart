import '../domain/account_repository.dart';

enum DeleteAccountPhase { initial, submitting, failure, invalidated }

class DeleteAccountState {
  const DeleteAccountState({
    this.phase = DeleteAccountPhase.initial,
    this.failure,
  });

  final DeleteAccountPhase phase;
  final AccountDeletionFailure? failure;

  bool get isSubmitting => phase == DeleteAccountPhase.submitting;

  bool get hasFailure => phase == DeleteAccountPhase.failure;

  bool get isInvalidated => phase == DeleteAccountPhase.invalidated;

  bool get canSubmit => !isSubmitting && !isInvalidated;
}
