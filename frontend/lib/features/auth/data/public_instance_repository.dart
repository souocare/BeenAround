import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/public_instance_info.dart';

enum PublicInstanceFailure { unavailable, unexpected }

class PublicInstanceException implements Exception {
  const PublicInstanceException(this.failure);

  final PublicInstanceFailure failure;
}

abstract interface class PublicInstanceRepository {
  Future<PublicInstanceInfo> getInfo();
}

class ApiPublicInstanceRepository implements PublicInstanceRepository {
  const ApiPublicInstanceRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<PublicInstanceInfo> getInfo() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'instance',
      );

      final data = response.data;

      if (response.statusCode != 200 || data == null) {
        throw const PublicInstanceException(PublicInstanceFailure.unexpected);
      }

      return PublicInstanceInfo.fromJson(data);
    } on DioException catch (error) {
      if (error.response == null || error.response?.statusCode == 503) {
        throw const PublicInstanceException(PublicInstanceFailure.unavailable);
      }

      throw const PublicInstanceException(PublicInstanceFailure.unexpected);
    } on PublicInstanceException {
      rethrow;
    } catch (_) {
      throw const PublicInstanceException(PublicInstanceFailure.unexpected);
    }
  }
}
