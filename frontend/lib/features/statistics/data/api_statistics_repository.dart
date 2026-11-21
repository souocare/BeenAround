import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_error_mapper.dart';

import '../domain/statistics_overview.dart';
import '../domain/statistics_repository.dart';

/// Authenticated REST implementation of StatisticsRepository.
class ApiStatisticsRepository implements StatisticsRepository {
  const ApiStatisticsRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<StatisticsOverview> getOverview() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/overview',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing Statistics Overview response.');
      }

      return StatisticsOverview.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }
}
