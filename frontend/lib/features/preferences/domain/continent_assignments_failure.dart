enum ContinentAssignmentsFailure {
  unauthorized,
  notFound,
  validation,
  unavailable,
  unexpected,
}

class ContinentAssignmentsException implements Exception {
  const ContinentAssignmentsException(this.failure);

  final ContinentAssignmentsFailure failure;
}
