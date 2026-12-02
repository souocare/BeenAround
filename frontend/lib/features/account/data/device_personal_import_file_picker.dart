import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../domain/personal_import_failure.dart';
import '../domain/personal_import_file.dart';
import '../domain/personal_import_file_picker.dart';

final class DevicePersonalImportFilePicker implements PersonalImportFilePicker {
  const DevicePersonalImportFilePicker();

  @override
  Future<PersonalImportFile?> pickFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );

      if (files.isEmpty) {
        return null;
      }

      if (files.length != 1) {
        throw const PersonalImportException(
          PersonalImportFailure.fileReadFailed,
        );
      }

      final selected = files.single;

      if (selected.extension?.toLowerCase() != 'json') {
        throw const PersonalImportException(
          PersonalImportFailure.invalidDocument,
        );
      }

      final size = selected.lengthSync() ?? await selected.length();

      if (size != null) {
        if (size > PersonalImportFile.maxSizeBytes) {
          throw const PersonalImportException(
            PersonalImportFailure.fileTooLarge,
          );
        }

        if (size <= 0) {
          throw const PersonalImportException(
            PersonalImportFailure.invalidDocument,
          );
        }
      }

      final bytes = await _readFile(selected);

      if (bytes.isEmpty) {
        throw const PersonalImportException(
          PersonalImportFailure.invalidDocument,
        );
      }

      return PersonalImportFile(bytes: bytes, filename: selected.name);
    } on PersonalImportException {
      rethrow;
    } catch (_) {
      throw const PersonalImportException(PersonalImportFailure.fileReadFailed);
    }
  }

  Future<Uint8List> _readFile(PlatformFile file) async {
    final builder = BytesBuilder(copy: false);

    await for (final chunk in file.readAsByteStream()) {
      if (builder.length + chunk.length > PersonalImportFile.maxSizeBytes) {
        throw const PersonalImportException(PersonalImportFailure.fileTooLarge);
      }

      builder.add(chunk);
    }

    return builder.takeBytes();
  }
}
