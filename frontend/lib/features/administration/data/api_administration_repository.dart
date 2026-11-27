import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/admin_overview.dart';
import '../domain/administration_failure.dart';
import '../domain/administration_repository.dart';
import '../domain/admin_users_page.dart';
import '../domain/user_management_repository.dart';

class ApiAdministrationRepository
    implements AdministrationRepository, UserManagementRepository {
  const ApiAdministrationRepository({required this.apiClient});

  final ApiClient apiClient;

  static const _overviewEndpoint = 'admin/overview';
  static const _usersEndpoint = 'admin/users';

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
}
