import '../domain/personal_import_preview.dart';
import '../domain/personal_import_summary.dart';

/// Maps the native personal import API contract to domain models.
abstract final class PersonalImportResponseMapper {
  static final RegExp _tokenPattern = RegExp(r'^[0-9a-f]{64}$');

  static PersonalImportPreview parsePreview(Object? value) {
    final json = _object(value);

    final summaryValue = _required(json, 'summary');

    final preview = PersonalImportPreview(
      canImport: _boolean(json, 'can_import'),
      hasChanges: _boolean(json, 'has_changes'),
      includePreferences: _boolean(json, 'include_preferences'),
      summary: summaryValue == null ? null : _parseSummary(summaryValue),
      catalogIssues: _array(
        json,
        'catalog_issues',
      ).map(_parseCatalogIssue).toList(),
      conflicts: _array(json, 'conflicts').map(_parseConflict).toList(),
      warnings: _array(json, 'warnings').map(_parseWarning).toList(),
      previewToken: _nullableString(json, 'preview_token'),
    );

    _validatePreview(preview);

    return preview;
  }

  static PersonalImportSummary parseImportResult(Object? value) {
    final json = _object(value);

    final summary = _parseSummary(_required(json, 'summary'));

    if (summary.conflictingRecords != 0) {
      throw const FormatException(
        'Successful import contains conflicting records.',
      );
    }

    return summary;
  }

  static PersonalImportSummary _parseSummary(Object? value) {
    final json = _object(value);

    final summary = PersonalImportSummary(
      countryVisits: _parseCounts(_required(json, 'country_visits')),
      cityVisits: _parseCounts(_required(json, 'city_visits')),
      flights: _parseCounts(_required(json, 'flights')),
      trips: _parseCounts(_required(json, 'trips')),
      residences: _parseCounts(_required(json, 'residences')),
      wishlistEntries: _parseCounts(_required(json, 'wishlist_entries')),
      newRecords: _count(json, 'new_records'),
      unchangedRecords: _count(json, 'unchanged_records'),
      conflictingRecords: _count(json, 'conflicting_records'),
      newAssociations: _count(json, 'new_associations'),
      unchangedAssociations: _count(json, 'unchanged_associations'),
      preferencesChanged: _boolean(json, 'preferences_changed'),
      continentOverridesChanged: _count(json, 'continent_overrides_changed'),
    );

    _validateSummary(summary);

    return summary;
  }

  static PersonalImportRecordCounts _parseCounts(Object? value) {
    final json = _object(value);

    return PersonalImportRecordCounts(
      newCount: _count(json, 'new'),
      unchangedCount: _count(json, 'unchanged'),
      conflictCount: _count(json, 'conflicts'),
    );
  }

  static PersonalImportCatalogIssue _parseCatalogIssue(Object? value) {
    final json = _object(value);

    final sourceId = _required(json, 'source_id');

    if (sourceId is! String && sourceId is! int) {
      throw const FormatException('Invalid catalog reference identity.');
    }

    return PersonalImportCatalogIssue(
      kind: switch (_string(json, 'kind')) {
        'country' => PersonalImportCatalogKind.country,
        'city' => PersonalImportCatalogKind.city,
        'airport' => PersonalImportCatalogKind.airport,
        'airline' => PersonalImportCatalogKind.airline,
        _ => throw const FormatException('Unknown catalog reference kind.'),
      },
      sourceId: sourceId.toString(),
      code: switch (_string(json, 'code')) {
        'not_found' => PersonalImportCatalogIssueCode.notFound,
        'identity_mismatch' => PersonalImportCatalogIssueCode.identityMismatch,
        'ambiguous' => PersonalImportCatalogIssueCode.ambiguous,
        'insufficient_identity' =>
          PersonalImportCatalogIssueCode.insufficientIdentity,
        _ => throw const FormatException('Unknown catalog issue code.'),
      },
    );
  }

  static PersonalImportConflict _parseConflict(Object? value) {
    final json = _object(value);

    return PersonalImportConflict(
      kind: _recordKind(_string(json, 'kind')),
      sourceId: _string(json, 'source_id'),
      code: switch (_string(json, 'code')) {
        'record_content_mismatch' =>
          PersonalImportConflictCode.recordContentMismatch,
        'wishlist_destination_mismatch' =>
          PersonalImportConflictCode.wishlistDestinationMismatch,
        'residence_overlap' => PersonalImportConflictCode.residenceOverlap,
        _ => throw const FormatException('Unknown import conflict code.'),
      },
      existingId: _nullableString(json, 'existing_id'),
    );
  }

  static PersonalImportWarning _parseWarning(Object? value) {
    final json = _object(value);

    return PersonalImportWarning(
      kind: _recordKind(_string(json, 'kind')),
      sourceId: _string(json, 'source_id'),
      code: switch (_string(json, 'code')) {
        'source_residence_overlap' =>
          PersonalImportWarningCode.sourceResidenceOverlap,
        _ => throw const FormatException('Unknown import warning code.'),
      },
      relatedId: _nullableString(json, 'related_id'),
    );
  }

  static PersonalImportRecordKind _recordKind(String value) {
    return switch (value) {
      'country_visit' => PersonalImportRecordKind.countryVisit,
      'city_visit' => PersonalImportRecordKind.cityVisit,
      'flight' => PersonalImportRecordKind.flight,
      'trip' => PersonalImportRecordKind.trip,
      'residence' => PersonalImportRecordKind.residence,
      'wishlist_entry' => PersonalImportRecordKind.wishlistEntry,
      _ => throw const FormatException('Unknown personal record kind.'),
    };
  }

  static void _validateSummary(PersonalImportSummary summary) {
    final collections = [
      summary.countryVisits,
      summary.cityVisits,
      summary.flights,
      summary.trips,
      summary.residences,
      summary.wishlistEntries,
    ];

    var newCount = 0;
    var unchangedCount = 0;
    var conflictCount = 0;

    for (final collection in collections) {
      newCount += collection.newCount;
      unchangedCount += collection.unchangedCount;
      conflictCount += collection.conflictCount;
    }

    if (newCount != summary.newRecords ||
        unchangedCount != summary.unchangedRecords ||
        conflictCount != summary.conflictingRecords) {
      throw const FormatException('Inconsistent import summary.');
    }
  }

  static void _validatePreview(PersonalImportPreview preview) {
    final summary = preview.summary;
    final token = preview.previewToken;

    if (token != null && !_tokenPattern.hasMatch(token)) {
      throw const FormatException('Invalid import preview token.');
    }

    if (preview.catalogIssues.isNotEmpty) {
      if (preview.canImport ||
          preview.hasChanges ||
          summary != null ||
          token != null ||
          preview.conflicts.isNotEmpty ||
          preview.warnings.isNotEmpty) {
        throw const FormatException('Inconsistent unresolved import preview.');
      }

      return;
    }

    if (summary == null) {
      throw const FormatException('Missing import summary.');
    }

    if (summary.conflictingRecords != preview.conflicts.length) {
      throw const FormatException('Inconsistent import conflict count.');
    }

    final expectedCanImport = preview.conflicts.isEmpty;

    if (preview.canImport != expectedCanImport ||
        (token != null) != expectedCanImport) {
      throw const FormatException('Inconsistent import availability.');
    }

    final expectedHasChanges =
        summary.newRecords > 0 ||
        summary.newAssociations > 0 ||
        summary.preferencesChanged ||
        summary.continentOverridesChanged > 0;

    if (preview.hasChanges != expectedHasChanges) {
      throw const FormatException('Inconsistent import changes.');
    }

    if (!preview.includePreferences &&
        (summary.preferencesChanged || summary.continentOverridesChanged > 0)) {
      throw const FormatException('Unexpected preference changes.');
    }
  }

  static Map<String, Object?> _object(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Expected a JSON object.');
    }

    return value;
  }

  static Object? _required(Map<String, Object?> json, String key) {
    if (!json.containsKey(key)) {
      throw FormatException('Missing import response field: $key.');
    }

    return json[key];
  }

  static List<Object?> _array(Map<String, Object?> json, String key) {
    final value = _required(json, key);

    if (value is! List<Object?>) {
      throw FormatException('Invalid import response array: $key.');
    }

    return value;
  }

  static String _string(Map<String, Object?> json, String key) {
    final value = _required(json, key);

    if (value is! String || value.isEmpty) {
      throw FormatException('Invalid import response string: $key.');
    }

    return value;
  }

  static String? _nullableString(Map<String, Object?> json, String key) {
    final value = _required(json, key);

    if (value == null) {
      return null;
    }

    if (value is! String || value.isEmpty) {
      throw FormatException('Invalid import response string: $key.');
    }

    return value;
  }

  static bool _boolean(Map<String, Object?> json, String key) {
    final value = _required(json, key);

    if (value is! bool) {
      throw FormatException('Invalid import response boolean: $key.');
    }

    return value;
  }

  static int _count(Map<String, Object?> json, String key) {
    final value = _required(json, key);

    if (value is! int || value < 0) {
      throw FormatException('Invalid import response count: $key.');
    }

    return value;
  }
}
