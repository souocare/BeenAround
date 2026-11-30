import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/personal_export_file.dart';
import '../domain/personal_export_repository.dart';

class ApiPersonalExportRepository implements PersonalExportRepository {
  const ApiPersonalExportRepository({required this.apiClient});

  final ApiClient apiClient;

  static final RegExp _filenamePattern = RegExp(
    r'^beenaround-export-\d{4}-\d{2}-\d{2}\.json$',
  );

  static final RegExp _contentDispositionPattern = RegExp(
    r'(?:^|;)\s*filename\s*=\s*(?:"([^"]+)"|([^;]+))',
    caseSensitive: false,
  );

  @override
  Future<PersonalExportFile> exportPersonalData() async {
    try {
      final response = await apiClient.dio.get<List<int>>(
        'account/export',
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'Accept': PersonalExportFile.mimeType},
        ),
      );

      final bytes = response.data;

      if (response.statusCode != 200 || bytes == null || bytes.isEmpty) {
        throw const PersonalExportException(
          PersonalExportFailure.invalidResponse,
        );
      }

      final contentType = response.headers
          .value(Headers.contentTypeHeader)
          ?.split(';')
          .first
          .trim()
          .toLowerCase();

      if (contentType != PersonalExportFile.mimeType) {
        throw const PersonalExportException(
          PersonalExportFailure.invalidResponse,
        );
      }

      return PersonalExportFile(
        bytes: Uint8List.fromList(bytes),
        filename: _resolveFilename(
          response.headers.value('content-disposition'),
        ),
      );
    } on DioException catch (error) {
      throw _mapError(error);
    } on PersonalExportException {
      rethrow;
    } catch (_) {
      throw const PersonalExportException(PersonalExportFailure.unexpected);
    }
  }

  String _resolveFilename(String? contentDisposition) {
    if (contentDisposition != null) {
      final match = _contentDispositionPattern.firstMatch(contentDisposition);

      final filename = (match?.group(1) ?? match?.group(2))?.trim();

      if (filename != null && _filenamePattern.hasMatch(filename)) {
        return filename;
      }
    }

    return _fallbackFilename();
  }

  String _fallbackFilename() {
    final now = DateTime.now().toUtc();

    final year = now.year.toString().padLeft(4, '0');
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');

    return 'beenaround-export-$year-$month-$day.json';
  }

  PersonalExportException _mapError(DioException error) {
    final statusCode = error.response?.statusCode;

    switch (statusCode) {
      case 401:
        return const PersonalExportException(
          PersonalExportFailure.unauthorized,
        );

      case 503:
        return const PersonalExportException(PersonalExportFailure.unavailable);

      default:
        if (error.response == null) {
          return const PersonalExportException(
            PersonalExportFailure.unavailable,
          );
        }

        return const PersonalExportException(PersonalExportFailure.unexpected);
    }
  }
}
