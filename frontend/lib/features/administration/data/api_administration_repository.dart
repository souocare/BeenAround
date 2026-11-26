import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/admin_overview.dart';
import '../domain/administration_failure.dart';
import '../domain/administration_repository.dart';

class ApiAdministrationRepository implements AdministrationRepository {
  const ApiAdministrationRepository({required this.apiClient});

  final ApiClient apiClient;

  static const _overviewEndpoint = 'admin/overview';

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
}
