import '../domain/account.dart';
import '../domain/account_repository.dart';

enum AccountPhase { initial, loading, ready, saving, failure }

class AccountState {
  const AccountState({
    this.phase = AccountPhase.initial,
    this.account,
    this.failure,
    this.conflictField,
  });

  final AccountPhase phase;
  final Account? account;
  final AccountFailure? failure;
  final String? conflictField;

  bool get isLoading => phase == AccountPhase.loading;

  bool get isSaving => phase == AccountPhase.saving;

  bool get isReady => phase == AccountPhase.ready;

  bool get hasError => phase == AccountPhase.failure;

  bool get hasAccount => account != null;
}
