import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/continent_assignment.dart';
import '../domain/continent_assignments_failure.dart';
import '../domain/continent_assignments_repository.dart';

class ApiContinentAssignmentsRepository
    implements ContinentAssignmentsRepository {
  const ApiContinentAssignmentsRepository({required this.apiClient});

  final ApiClient apiClient;

  static const _endpoint = 'account/continent-assignments';

  @override
  Future<List<ContinentAssignment>> getAssignments() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(_endpoint);

      final data = response.data;

      if (data == null || data['items'] is! List) {
        throw const FormatException('Invalid continent assignments response.');
      }

      final items = data['items'] as List;

      return List<ContinentAssignment>.unmodifiable(
        items.map((item) {
          if (item is! Map<String, dynamic>) {
            throw const FormatException('Invalid continent assignment item.');
          }

          return ContinentAssignment.fromJson(item);
        }),
      );
    } on DioException catch (error) {
      throw _mapError(error);
    } on ContinentAssignmentsException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const ContinentAssignmentsException(
        ContinentAssignmentsFailure.unexpected,
      );
    }
  }

  @override
  Future<ContinentAssignment> setAssignment({
    required String countryCode,
    required String continent,
  }) async {
    try {
      final response = await apiClient.dio.put<Map<String, dynamic>>(
        '$_endpoint/$countryCode',
        data: {'continent': continent},
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing continent assignment response.');
      }

      return ContinentAssignment.fromJson(data);
    } on DioException catch (error) {
      throw _mapError(error);
    } on ContinentAssignmentsException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const ContinentAssignmentsException(
        ContinentAssignmentsFailure.unexpected,
      );
    }
  }

  @override
  Future<ContinentAssignment> resetAssignment({
    required String countryCode,
  }) async {
    try {
      final response = await apiClient.dio.delete<Map<String, dynamic>>(
        '$_endpoint/$countryCode',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing continent assignment response.');
      }

      return ContinentAssignment.fromJson(data);
    } on DioException catch (error) {
      throw _mapError(error);
    } on ContinentAssignmentsException {
      rethrow;
    } catch (error) {
      if (error is StateError) rethrow;

      throw const ContinentAssignmentsException(
        ContinentAssignmentsFailure.unexpected,
      );
    }
  }

  ContinentAssignmentsException _mapError(DioException error) {
    final statusCode = error.response?.statusCode;

    switch (statusCode) {
      case 401:
        return const ContinentAssignmentsException(
          ContinentAssignmentsFailure.unauthorized,
        );

      case 404:
        return const ContinentAssignmentsException(
          ContinentAssignmentsFailure.notFound,
        );

      case 422:
        return const ContinentAssignmentsException(
          ContinentAssignmentsFailure.validation,
        );

      case 503:
        return const ContinentAssignmentsException(
          ContinentAssignmentsFailure.unavailable,
        );

      default:
        if (error.response == null) {
          return const ContinentAssignmentsException(
            ContinentAssignmentsFailure.unavailable,
          );
        }

        return const ContinentAssignmentsException(
          ContinentAssignmentsFailure.unexpected,
        );
    }
  }
}
