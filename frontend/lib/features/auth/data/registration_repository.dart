import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/registration_request.dart';
import '../domain/registration_result.dart';

enum RegistrationFailure {
  registrationDisabled,
  identityConflict,
  validation,
  unavailable,
  unexpected,
}

class RegistrationException implements Exception {
  const RegistrationException(this.failure);

  final RegistrationFailure failure;
}

abstract interface class RegistrationRepository {
  Future<RegistrationResult> register(RegistrationRequest request);
}

class ApiRegistrationRepository implements RegistrationRepository {
  const ApiRegistrationRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<RegistrationResult> register(RegistrationRequest request) async {
    try {
      final response = await apiClient.dio.post<Map<String, dynamic>>(
        'auth/register',
        data: request.toJson(),
      );

      final data = response.data;

      if (response.statusCode != 201 || data == null) {
        throw const RegistrationException(RegistrationFailure.unexpected);
      }

      return RegistrationResult.fromJson(data);
    } on DioException catch (error) {
      final failure = switch (error.response?.statusCode) {
        403 => RegistrationFailure.registrationDisabled,
        409 => RegistrationFailure.identityConflict,
        422 => RegistrationFailure.validation,
        503 || null => RegistrationFailure.unavailable,
        _ => RegistrationFailure.unexpected,
      };

      throw RegistrationException(failure);
    } on RegistrationException {
      rethrow;
    } catch (_) {
      throw const RegistrationException(RegistrationFailure.unexpected);
    }
  }
}
