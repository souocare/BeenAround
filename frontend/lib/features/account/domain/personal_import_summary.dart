/// Import decisions for a single personal record collection.
final class PersonalImportRecordCounts {
  const PersonalImportRecordCounts({
    required this.newCount,
    required this.unchangedCount,
    required this.conflictCount,
  });

  final int newCount;
  final int unchangedCount;
  final int conflictCount;

  int get totalCount => newCount + unchangedCount + conflictCount;
}

/// Summary of the changes planned or committed by an import.
final class PersonalImportSummary {
  const PersonalImportSummary({
    required this.countryVisits,
    required this.cityVisits,
    required this.flights,
    required this.trips,
    required this.residences,
    required this.wishlistEntries,
    required this.newRecords,
    required this.unchangedRecords,
    required this.conflictingRecords,
    required this.newAssociations,
    required this.unchangedAssociations,
    required this.preferencesChanged,
    required this.continentOverridesChanged,
  });

  final PersonalImportRecordCounts countryVisits;
  final PersonalImportRecordCounts cityVisits;
  final PersonalImportRecordCounts flights;
  final PersonalImportRecordCounts trips;
  final PersonalImportRecordCounts residences;
  final PersonalImportRecordCounts wishlistEntries;

  final int newRecords;
  final int unchangedRecords;
  final int conflictingRecords;

  final int newAssociations;
  final int unchangedAssociations;

  final bool preferencesChanged;
  final int continentOverridesChanged;
}
