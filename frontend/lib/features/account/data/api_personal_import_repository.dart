import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/personal_import_failure.dart';
import '../domain/personal_import_file.dart';
import '../domain/personal_import_preview.dart';
import '../domain/personal_import_repository.dart';
import '../domain/personal_import_summary.dart';
import 'personal_import_response_mapper.dart';

final class ApiPersonalImportRepository implements PersonalImportRepository {
  const ApiPersonalImportRepository({required this.apiClient});

  final ApiClient apiClient;

  static const String _previewPath = 'account/import/preview';
  static const String _importPath = 'account/import';

  static const String _previewTokenHeader = 'X-Import-Preview-Token';

  static const Duration _operationTimeout = Duration(minutes: 2);

  @override
  Future<PersonalImportPreview> previewPersonalImport({
    required PersonalImportFile file,
    required bool includePreferences,
  }) async {
    return _execute(() async {
      final response = await apiClient.dio.post<Object?>(
        _previewPath,
        data: _encodeRequestBody(file),
        queryParameters: {'include_preferences': includePreferences},
        options: _requestOptions(),
      );

      _validateResponse(response);

      final preview = PersonalImportResponseMapper.parsePreview(response.data);

      if (preview.includePreferences != includePreferences) {
        throw const PersonalImportException(
          PersonalImportFailure.invalidResponse,
        );
      }

      return preview;
    });
  }

  @override
  Future<PersonalImportSummary> importPersonalData({
    required PersonalImportFile file,
    required bool includePreferences,
    required String previewToken,
  }) async {
    return _execute(() async {
      final response = await apiClient.dio.post<Object?>(
        _importPath,
        data: _encodeRequestBody(file),
        queryParameters: {'include_preferences': includePreferences},
        options: _requestOptions(previewToken: previewToken),
      );

      _validateResponse(response);

      final summary = PersonalImportResponseMapper.parseImportResult(
        response.data,
      );

      if (!includePreferences &&
          (summary.preferencesChanged ||
              summary.continentOverridesChanged > 0)) {
        throw const PersonalImportException(
          PersonalImportFailure.invalidResponse,
        );
      }

      return summary;
    });
  }

  Options _requestOptions({String? previewToken}) {
    return Options(
      contentType: PersonalImportFile.mimeType,
      responseType: ResponseType.json,
      sendTimeout: _operationTimeout,
      receiveTimeout: _operationTimeout,
      headers: {
        'Accept': PersonalImportFile.mimeType,
        _previewTokenHeader: ?previewToken,
      },
    );
  }

  String _encodeRequestBody(PersonalImportFile file) {
    if (file.sizeBytes > PersonalImportFile.maxSizeBytes) {
      throw const PersonalImportException(PersonalImportFailure.fileTooLarge);
    }

    if (file.bytes.isEmpty) {
      throw const PersonalImportException(
        PersonalImportFailure.invalidDocument,
      );
    }

    final String content;

    try {
      content = utf8.decode(file.bytes);
    } on FormatException {
      throw const PersonalImportException(
        PersonalImportFailure.invalidDocument,
      );
    }

    // Ensure the original UTF-8 document survives conversion to a
    // replayable HTTP request body without any byte modifications.
    final encoded = utf8.encode(content);

    if (encoded.length != file.bytes.length) {
      throw const PersonalImportException(
        PersonalImportFailure.invalidDocument,
      );
    }

    for (var index = 0; index < encoded.length; index++) {
      if (encoded[index] != file.bytes[index]) {
        throw const PersonalImportException(
          PersonalImportFailure.invalidDocument,
        );
      }
    }

    return content;
  }

  void _validateResponse(Response<Object?> response) {
    final contentType = response.headers
        .value(Headers.contentTypeHeader)
        ?.split(';')
        .first
        .trim()
        .toLowerCase();

    if (response.statusCode != 200 ||
        response.data == null ||
        contentType != PersonalImportFile.mimeType) {
      throw const PersonalImportException(
        PersonalImportFailure.invalidResponse,
      );
    }
  }

  Future<T> _execute<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } on DioException catch (error) {
      throw _mapError(error);
    } on FormatException {
      throw const PersonalImportException(
        PersonalImportFailure.invalidResponse,
      );
    } on PersonalImportException {
      rethrow;
    } catch (_) {
      throw const PersonalImportException(PersonalImportFailure.unexpected);
    }
  }

  PersonalImportException _mapError(DioException error) {
    final statusCode = error.response?.statusCode;

    switch (statusCode) {
      case 401:
        return const PersonalImportException(
          PersonalImportFailure.unauthorized,
        );

      case 403:
        return const PersonalImportException(PersonalImportFailure.forbidden);

      case 409:
        return _mapConflict(error.response?.data);

      case 413:
        return const PersonalImportException(
          PersonalImportFailure.fileTooLarge,
        );

      case 415:
        return const PersonalImportException(
          PersonalImportFailure.unsupportedMediaType,
        );

      case 422:
        return const PersonalImportException(
          PersonalImportFailure.invalidDocument,
        );

      case 503:
        return const PersonalImportException(PersonalImportFailure.unavailable);

      default:
        if (error.response == null) {
          return const PersonalImportException(
            PersonalImportFailure.unavailable,
          );
        }

        return const PersonalImportException(PersonalImportFailure.unexpected);
    }
  }

  PersonalImportException _mapConflict(Object? value) {
    if (value is Map<String, Object?>) {
      final detail = value['detail'];

      if (detail is Map<String, Object?>) {
        switch (detail['code']) {
          case 'stale_preview':
            return const PersonalImportException(
              PersonalImportFailure.stalePreview,
            );

          case 'import_blocked':
            return const PersonalImportException(
              PersonalImportFailure.importBlocked,
            );
        }
      }
    }

    return const PersonalImportException(PersonalImportFailure.unexpected);
  }
}
