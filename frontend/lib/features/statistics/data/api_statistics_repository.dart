import 'package:beenaround/features/statistics/domain/aviation_overview.dart';
import 'package:beenaround/features/statistics/domain/aviation_rankings.dart';
import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/trip_insights.dart';
import 'package:beenaround/features/statistics/domain/trip_records.dart';
import 'package:beenaround/features/statistics/domain/trip_statistics_overview.dart';
import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_error_mapper.dart';

import '../domain/statistics_overview.dart';
import '../domain/statistics_repository.dart';
import '../domain/statistics_timeline.dart';
import '../domain/statistics_highlights.dart';
import '../domain/geography_rankings.dart';
import '../domain/aviation_flight_records.dart';
import '../domain/aviation_flight_activity.dart';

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

  @override
  Future<StatisticsTimeline> getTimeline() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/timeline',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing Statistics Timeline response.');
      }

      return StatisticsTimeline.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<StatisticsHighlights> getHighlights() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/highlights',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing Statistics Highlights response.');
      }

      return StatisticsHighlights.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<GeographyRankings> getGeographyRankings() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/geography/rankings',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing Geography Rankings response.');
      }

      return GeographyRankings.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<GeographyMilestones> getGeographyMilestones() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/geography/milestones',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing Geography Milestones response.');
      }

      return GeographyMilestones.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/geography/personal-details',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException(
          'Missing Geography Personal Details response.',
        );
      }

      return GeographyPersonalDetails.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<AviationOverview> getAviationOverview() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/aviation/overview',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing Aviation Overview response.');
      }

      return AviationOverview.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<AviationRankings> getAviationRankings() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/aviation/rankings',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing Aviation Rankings response.');
      }

      return AviationRankings.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<AviationFlightRecords> getAviationFlightRecords() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/aviation/records',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException(
          'Missing Aviation Flight Records response.',
        );
      }

      return AviationFlightRecords.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<AviationFlightActivity> getAviationFlightActivity() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/aviation/activity',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException(
          'Missing Aviation Flight Activity response.',
        );
      }

      return AviationFlightActivity.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<TripStatisticsOverview> getTripStatisticsOverview() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/trips/overview',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException(
          'Missing Trip Statistics Overview response.',
        );
      }

      return TripStatisticsOverview.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<TripRecords> getTripRecords() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/trips/records',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing Trip Records response.');
      }

      return TripRecords.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }

  @override
  Future<TripInsights> getTripInsights() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'statistics/trips/insights',
      );

      final data = response.data;

      if (data == null) {
        throw const FormatException('Missing Trip Insights response.');
      }

      return TripInsights.fromJson(data);
    } on DioException catch (error) {
      throw ApiErrorMapper.fromDioException(error);
    }
  }
}
