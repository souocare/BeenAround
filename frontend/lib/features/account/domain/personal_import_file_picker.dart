import 'personal_import_file.dart';

abstract interface class PersonalImportFilePicker {
  /// Select a native personal import document.
  ///
  /// Returns null when the user dismisses the file picker.
  Future<PersonalImportFile?> pickFile();
}
