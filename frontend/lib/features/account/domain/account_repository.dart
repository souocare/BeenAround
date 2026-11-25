import 'account.dart';
import 'account_update.dart';

enum AccountFailure {
  unauthorized,
  conflict,
  validation,
  incorrectPassword,
  unavailable,
  unexpected,
}

class AccountException implements Exception {
  const AccountException(this.failure, {this.field});

  final AccountFailure failure;
  final String? field;
}

abstract interface class AccountRepository {
  Future<Account> getAccount();

  Future<Account> updateAccount(AccountUpdate update);

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
}
