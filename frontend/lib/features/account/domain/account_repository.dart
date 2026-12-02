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

enum AccountDeletionFailure {
  unauthorized,
  incorrectPassword,
  lastActiveAdministrator,
  forbidden,
  validation,
  unavailable,
  uncertainOutcome,
  unexpected,
}

class AccountDeletionException implements Exception {
  const AccountDeletionException(this.failure);

  final AccountDeletionFailure failure;
}

abstract interface class AccountRepository {
  Future<Account> getAccount();

  Future<Account> updateAccount(AccountUpdate update);

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  /// Permanently deletes the authenticated account and its personal data.
  ///
  /// The account is determined exclusively by the authenticated session.
  /// Successful completion means the server confirmed account deletion.
  Future<void> deleteAccount({required String currentPassword});
}
