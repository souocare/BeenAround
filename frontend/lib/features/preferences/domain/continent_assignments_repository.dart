import 'continent_assignment.dart';

abstract interface class ContinentAssignmentsRepository {
  /// Returns the authenticated user's configurable continent assignments.
  Future<List<ContinentAssignment>> getAssignments();

  /// Sets the effective continent for a configurable country.
  Future<ContinentAssignment> setAssignment({
    required String countryCode,
    required String continent,
  });

  /// Restores the catalog's default continent for a configurable country.
  Future<ContinentAssignment> resetAssignment({required String countryCode});
}
