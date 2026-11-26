import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/preferences_failure.dart';
import '../domain/preferences_repository.dart';
import '../domain/user_preferences.dart';

class ApiPreferencesRepository implements PreferencesRepository {
  const ApiPreferencesRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<UserPreferences> getPreferences() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'account/preferences',
      );

      final data = response.data;

      if (data == null) {
        throw const PreferencesException(PreferencesFailure.unexpected);
      }

      return UserPreferences.fromJson(data);
    } on DioException catch (error) {
      throw _mapError(error);
    } on PreferencesException {
      rethrow;
    } catch (error) {
      if (error is StateError) {
        rethrow;
      }

      throw const PreferencesException(PreferencesFailure.unexpected);
    }
  }

  @override
  Future<UserPreferences> updatePreferences({
    AppearancePreference? appearance,
    LanguagePreference? language,
    DistanceUnit? distanceUnit,
    CountryCountingSystem? countryCountingSystem,
  }) async {
    final changes = <String, dynamic>{};

    if (appearance != null) {
      changes['appearance'] = appearance.name;
    }

    if (language != null) {
      changes['language'] = language.name;
    }

    if (distanceUnit != null) {
      changes['distance_unit'] = distanceUnit.name;
    }

    if (countryCountingSystem != null) {
      changes['country_counting_system'] = countryCountingSystem.apiValue;
    }

    try {
      final response = await apiClient.dio.patch<Map<String, dynamic>>(
        'account/preferences',
        data: changes,
      );

      final data = response.data;

      if (data == null) {
        throw const PreferencesException(PreferencesFailure.unexpected);
      }

      return UserPreferences.fromJson(data);
    } on DioException catch (error) {
      throw _mapError(error);
    } on PreferencesException {
      rethrow;
    } catch (error) {
      if (error is StateError) {
        rethrow;
      }

      throw const PreferencesException(PreferencesFailure.unexpected);
    }
  }

  PreferencesException _mapError(DioException error) {
    final statusCode = error.response?.statusCode;

    switch (statusCode) {
      case 401:
        return const PreferencesException(PreferencesFailure.unauthorized);

      case 422:
        return const PreferencesException(PreferencesFailure.validation);

      case 503:
        return const PreferencesException(PreferencesFailure.unavailable);

      default:
        if (error.response == null) {
          return const PreferencesException(PreferencesFailure.unavailable);
        }

        return const PreferencesException(PreferencesFailure.unexpected);
    }
  }
}
