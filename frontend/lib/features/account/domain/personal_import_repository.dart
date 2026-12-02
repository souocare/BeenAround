import 'personal_import_file.dart';
import 'personal_import_preview.dart';
import 'personal_import_summary.dart';

abstract interface class PersonalImportRepository {
  /// Analyze a document without modifying personal travel data.
  Future<PersonalImportPreview> previewPersonalImport({
    required PersonalImportFile file,
    required bool includePreferences,
  });

  /// Confirm a previously analyzed document.
  ///
  /// The server revalidates the preview before committing any changes.
  Future<PersonalImportSummary> importPersonalData({
    required PersonalImportFile file,
    required bool includePreferences,
    required String previewToken,
  });
}
