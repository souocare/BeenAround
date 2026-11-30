import 'package:beenaround/features/administration/domain/admin_user.dart';
import 'package:beenaround/features/administration/domain/admin_user_create_request.dart';
import 'package:beenaround/features/administration/domain/admin_user_creation_failure.dart';
import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/admin_overview.dart';
import '../domain/administration_failure.dart';
import '../domain/administration_repository.dart';
import '../domain/admin_users_page.dart';
import '../domain/user_management_repository.dart';
import '../domain/admin_session_revocation.dart';
import '../domain/admin_user_action_failure.dart';
import '../domain/admin_user_actions_repository.dart';
import '../domain/instance_settings.dart';
import '../domain/instance_settings_failure.dart';
import '../domain/instance_settings_repository.dart';
import '../domain/instance_settings_update_request.dart';

class ApiAdministrationRepository
    implements
        AdministrationRepository,
        UserManagementRepository,
        AdminUserActionsRepository,
        InstanceSettingsRepository {
  const ApiAdministrationRepository({required this.apiClient});

  final ApiClient apiClient;

  static const _overviewEndpoint = 'admin/overview';
  static const _usersEndpoint = 'admin/users';
  static const _settingsEndpoint = 'admin/settings';

  @override
  Future<InstanceSettings> getSettings() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        _settingsEndpoint,
      );

      if (response.statusCode != 200) {
        throw const FormatException(
          'Unexpected instance settings response status.',
        );
      }

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing instance settings response.');
      }

      return InstanceSettings.fromJson(data);
    } on DioException catch (error) {
      throw _mapError(error);
    } on AdministrationException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const AdministrationException(AdministrationFailure.unexpected);
    }
  }

  @override
  Future<InstanceSettings> updateSettings(
    InstanceSettingsUpdateRequest request,
  ) async {
    try {
      final response = await apiClient.dio.patch<Map<String, dynamic>>(
        _settingsEndpoint,
        data: request.toJson(),
      );

      if (response.statusCode != 200) {
        throw const FormatException(
          'Unexpected instance settings update status.',
        );
      }

      final data = response.data;

      if (data == null) {
        throw const FormatException(
          'Missing instance settings update response.',
        );
      }

      return InstanceSettings.fromJson(data);
    } on DioException catch (error) {
      if (error.response?.statusCode == 422) {
        throw const InstanceSettingsException(
          InstanceSettingsFailure.validation,
        );
      }

      throw _mapError(error);
    } on AdministrationException {
      rethrow;
    } on InstanceSettingsException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const AdministrationException(AdministrationFailure.unexpected);
    }
  }

  @override
  Future<AdminOverview> getOverview() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        _overviewEndpoint,
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing administrator overview response.');
      }

      return AdminOverview.fromJson(data);
    } on DioException catch (error) {
      throw _mapError(error);
    } on AdministrationException {
      rethrow;
    } catch (error) {
      // Preserve errors indicating invalid application lifecycle state.
      if (error is StateError) rethrow;

      throw const AdministrationException(AdministrationFailure.unexpected);
    }
  }

  AdministrationException _mapError(DioException error) {
    switch (error.response?.statusCode) {
      case 401:
        return const AdministrationException(
          AdministrationFailure.unauthorized,
        );

      case 403:
        return const AdministrationException(AdministrationFailure.forbidden);

      case 503:
        return const AdministrationException(AdministrationFailure.unavailable);
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return const AdministrationException(AdministrationFailure.unavailable);

      default:
        return const AdministrationException(AdministrationFailure.unexpected);
    }
  }

  @override
  Future<AdminUser> createUser(AdminUserCreateRequest request) async {
    try {
      final response = await apiClient.dio.post<Map<String, dynamic>>(
        _usersEndpoint,
        data: request.toJson(),
      );

      if (response.statusCode != 201) {
        throw const FormatException(
          'Unexpected administrative account creation status.',
        );
      }

      final data = response.data;

      if (data == null) {
        throw const FormatException(
          'Missing administrative account creation response.',
        );
      }

      return AdminUser.fromJson(data);
    } on DioException catch (error) {
      switch (error.response?.statusCode) {
        case 409:
          throw const AdminUserCreationException(
            AdminUserCreationFailure.conflict,
          );

        case 422:
          throw const AdminUserCreationException(
            AdminUserCreationFailure.validation,
          );

        default:
          throw _mapError(error);
      }
    } on AdministrationException {
      rethrow;
    } on AdminUserCreationException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const AdministrationException(AdministrationFailure.unexpected);
    }
  }

  @override
  Future<AdminUsersPage> getUsers({
    String? search,
    bool? isActive,
    bool? isAdmin,
    int limit = 25,
    int offset = 0,
  }) async {
    if (limit < 1 || limit > 100 || offset < 0) {
      throw ArgumentError('Invalid administrator users pagination parameters.');
    }

    final normalizedSearch = search?.trim();

    final queryParameters = <String, dynamic>{'limit': limit, 'offset': offset};

    if (normalizedSearch != null && normalizedSearch.isNotEmpty) {
      queryParameters['search'] = normalizedSearch;
    }

    if (isActive != null) {
      queryParameters['is_active'] = isActive;
    }

    if (isAdmin != null) {
      queryParameters['is_admin'] = isAdmin;
    }

    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        _usersEndpoint,
        queryParameters: queryParameters,
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing administrator users response.');
      }

      return AdminUsersPage.fromJson(data);
    } on DioException catch (error) {
      throw _mapError(error);
    } on AdministrationException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const AdministrationException(AdministrationFailure.unexpected);
    }
  }

  Exception _mapUserActionError(DioException error) {
    switch (error.response?.statusCode) {
      case 404:
        return const AdminUserActionException(AdminUserActionFailure.notFound);

      case 409:
        return const AdminUserActionException(AdminUserActionFailure.conflict);

      case 422:
        return const AdminUserActionException(
          AdminUserActionFailure.validation,
        );

      default:
        return _mapError(error);
    }
  }

  @override
  Future<AdminUser> setUserActive({
    required String userId,
    required bool isActive,
  }) async {
    try {
      final response = await apiClient.dio.patch<Map<String, dynamic>>(
        '$_usersEndpoint/${Uri.encodeComponent(userId)}/status',
        data: {'is_active': isActive},
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException(
          'Missing administrative user status response.',
        );
      }

      return AdminUser.fromJson(data);
    } on DioException catch (error) {
      throw _mapUserActionError(error);
    } on AdministrationException {
      rethrow;
    } on AdminUserActionException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const AdministrationException(AdministrationFailure.unexpected);
    }
  }

  @override
  Future<AdminUser> setUserAdmin({
    required String userId,
    required bool isAdmin,
  }) async {
    try {
      final response = await apiClient.dio.patch<Map<String, dynamic>>(
        '$_usersEndpoint/${Uri.encodeComponent(userId)}/admin-status',
        data: {'is_admin': isAdmin},
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException(
          'Missing administrative privileges response.',
        );
      }

      return AdminUser.fromJson(data);
    } on DioException catch (error) {
      throw _mapUserActionError(error);
    } on AdministrationException {
      rethrow;
    } on AdminUserActionException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const AdministrationException(AdministrationFailure.unexpected);
    }
  }

  @override
  Future<void> resetUserPassword({
    required String userId,
    required String newPassword,
  }) async {
    try {
      final response = await apiClient.dio.post<void>(
        '$_usersEndpoint/${Uri.encodeComponent(userId)}/password-reset',
        data: {'new_password': newPassword},
      );

      if (response.statusCode != 204) {
        throw const FormatException(
          'Unexpected administrative password reset status.',
        );
      }
    } on DioException catch (error) {
      throw _mapUserActionError(error);
    } on AdministrationException {
      rethrow;
    } on AdminUserActionException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const AdministrationException(AdministrationFailure.unexpected);
    }
  }

  @override
  Future<AdminSessionRevocation> revokeUserSessions({
    required String userId,
  }) async {
    try {
      final response = await apiClient.dio.post<Map<String, dynamic>>(
        '$_usersEndpoint/${Uri.encodeComponent(userId)}/sessions/revoke',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException(
          'Missing administrative session revocation response.',
        );
      }

      return AdminSessionRevocation.fromJson(data);
    } on DioException catch (error) {
      throw _mapUserActionError(error);
    } on AdministrationException {
      rethrow;
    } on AdminUserActionException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const AdministrationException(AdministrationFailure.unexpected);
    }
  }
}
