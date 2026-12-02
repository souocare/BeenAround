import 'personal_import_summary.dart';

enum PersonalImportRecordKind {
  countryVisit,
  cityVisit,
  flight,
  trip,
  residence,
  wishlistEntry,
}

enum PersonalImportCatalogKind { country, city, airport, airline }

enum PersonalImportCatalogIssueCode {
  notFound,
  identityMismatch,
  ambiguous,
  insufficientIdentity,
}

enum PersonalImportConflictCode {
  recordContentMismatch,
  wishlistDestinationMismatch,
  residenceOverlap,
}

enum PersonalImportWarningCode { sourceResidenceOverlap }

/// A catalog reference that could not be resolved by the server.
final class PersonalImportCatalogIssue {
  const PersonalImportCatalogIssue({
    required this.kind,
    required this.sourceId,
    required this.code,
  });

  final PersonalImportCatalogKind kind;
  final String sourceId;
  final PersonalImportCatalogIssueCode code;
}

/// A blocking conflict involving an imported personal record.
final class PersonalImportConflict {
  const PersonalImportConflict({
    required this.kind,
    required this.sourceId,
    required this.code,
    required this.existingId,
  });

  final PersonalImportRecordKind kind;
  final String sourceId;
  final PersonalImportConflictCode code;
  final String? existingId;
}

/// A non-blocking condition identified during import analysis.
final class PersonalImportWarning {
  const PersonalImportWarning({
    required this.kind,
    required this.sourceId,
    required this.code,
    required this.relatedId,
  });

  final PersonalImportRecordKind kind;
  final String sourceId;
  final PersonalImportWarningCode code;
  final String? relatedId;
}

/// Read-only analysis of a native personal import document.
final class PersonalImportPreview {
  PersonalImportPreview({
    required this.canImport,
    required this.hasChanges,
    required this.includePreferences,
    required this.summary,
    required List<PersonalImportCatalogIssue> catalogIssues,
    required List<PersonalImportConflict> conflicts,
    required List<PersonalImportWarning> warnings,
    required this.previewToken,
  }) : catalogIssues = List.unmodifiable(catalogIssues),
       conflicts = List.unmodifiable(conflicts),
       warnings = List.unmodifiable(warnings);

  final bool canImport;
  final bool hasChanges;
  final bool includePreferences;

  final PersonalImportSummary? summary;

  final List<PersonalImportCatalogIssue> catalogIssues;
  final List<PersonalImportConflict> conflicts;
  final List<PersonalImportWarning> warnings;

  final String? previewToken;

  bool get canConfirm =>
      canImport &&
      hasChanges &&
      summary != null &&
      previewToken != null &&
      catalogIssues.isEmpty &&
      conflicts.isEmpty;
}
