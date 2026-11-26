import '../domain/continent_assignment.dart';
import '../domain/continent_assignments_failure.dart';

enum ContinentAssignmentsPhase { initial, loading, ready, failure }

class ContinentAssignmentsState {
  const ContinentAssignmentsState({
    this.phase = ContinentAssignmentsPhase.initial,
    this.assignments = const [],
    this.isSaving = false,
    this.savingCountryCode,
    this.failure,
    this.actionFailure,
  });

  final ContinentAssignmentsPhase phase;

  final List<ContinentAssignment> assignments;

  final bool isSaving;

  final String? savingCountryCode;

  /// Error preventing the initial list from being loaded.
  final ContinentAssignmentsFailure? failure;

  /// Error from a mutation while preserving the confirmed assignments.
  final ContinentAssignmentsFailure? actionFailure;

  ContinentAssignment? assignmentFor(String countryCode) {
    for (final assignment in assignments) {
      if (assignment.countryCode == countryCode) {
        return assignment;
      }
    }

    return null;
  }
}
