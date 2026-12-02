import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/account.dart';
import '../domain/account_repository.dart';
import '../domain/account_update.dart';

class ApiAccountRepository implements AccountRepository {
  const ApiAccountRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<Account> getAccount() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'account/me',
      );

      final data = response.data;

      if (data == null) {
        throw const AccountException(AccountFailure.unexpected);
      }

      return Account.fromJson(data);
    } on DioException catch (error) {
      throw _mapError(error);
    } on AccountException {
      rethrow;
    } catch (_) {
      throw const AccountException(AccountFailure.unexpected);
    }
  }

  @override
  Future<Account> updateAccount(AccountUpdate update) async {
    try {
      final response = await apiClient.dio.patch<Map<String, dynamic>>(
        'account/me',
        data: update.toJson(),
      );

      final data = response.data;

      if (data == null) {
        throw const AccountException(AccountFailure.unexpected);
      }

      return Account.fromJson(data);
    } on DioException catch (error) {
      throw _mapError(error);
    } on AccountException {
      rethrow;
    } catch (error) {
      if (error is StateError) {
        rethrow;
      }

      throw const AccountException(AccountFailure.unexpected);
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await apiClient.dio.post<void>(
        'account/me/change-password',
        data: {
          'current_password': currentPassword,
          'new_password': newPassword,
        },
      );
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> deleteAccount({required String currentPassword}) async {
    try {
      final response = await apiClient.dio.delete<void>(
        'account/me',
        data: {'current_password': currentPassword},
      );

      if (response.statusCode != 204) {
        throw const AccountDeletionException(
          AccountDeletionFailure.uncertainOutcome,
        );
      }
    } on DioException catch (error) {
      throw _mapDeletionError(error);
    } on AccountDeletionException {
      rethrow;
    } catch (_) {
      throw const AccountDeletionException(
        AccountDeletionFailure.uncertainOutcome,
      );
    }
  }

  AccountDeletionException _mapDeletionError(DioException error) {
    final statusCode = error.response?.statusCode;

    switch (statusCode) {
      case 400:
        return const AccountDeletionException(
          AccountDeletionFailure.incorrectPassword,
        );

      case 401:
        return const AccountDeletionException(
          AccountDeletionFailure.unauthorized,
        );

      case 403:
        return const AccountDeletionException(AccountDeletionFailure.forbidden);

      case 409:
        final data = error.response?.data;
        final detail = data is Map ? data['detail'] : null;

        if (detail is Map && detail['code'] == 'last_active_administrator') {
          return const AccountDeletionException(
            AccountDeletionFailure.lastActiveAdministrator,
          );
        }

        return const AccountDeletionException(
          AccountDeletionFailure.unexpected,
        );

      case 422:
        return const AccountDeletionException(
          AccountDeletionFailure.validation,
        );

      default:
        if (error.type == DioExceptionType.connectionTimeout) {
          return const AccountDeletionException(
            AccountDeletionFailure.unavailable,
          );
        }

        if (statusCode == null || statusCode >= 500) {
          return const AccountDeletionException(
            AccountDeletionFailure.uncertainOutcome,
          );
        }

        return const AccountDeletionException(
          AccountDeletionFailure.unexpected,
        );
    }
  }

  AccountException _mapError(DioException error) {
    final statusCode = error.response?.statusCode;

    switch (statusCode) {
      case 400:
        return const AccountException(AccountFailure.incorrectPassword);

      case 401:
        return const AccountException(AccountFailure.unauthorized);

      case 409:
        return AccountException(
          AccountFailure.conflict,
          field: _conflictField(error.response?.data),
        );

      case 422:
        return const AccountException(AccountFailure.validation);

      case 503:
        return const AccountException(AccountFailure.unavailable);

      default:
        if (error.response == null) {
          return const AccountException(AccountFailure.unavailable);
        }

        return const AccountException(AccountFailure.unexpected);
    }
  }

  String? _conflictField(Object? responseData) {
    if (responseData is! Map) {
      return null;
    }

    final detail = responseData['detail'];

    if (detail == 'Username is already in use.') {
      return 'username';
    }

    if (detail == 'Email is already in use.') {
      return 'email';
    }

    return null;
  }
}
