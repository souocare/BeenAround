/// Failures that may occur during the personal import workflow.
enum PersonalImportFailure {
  unauthorized,
  forbidden,
  unavailable,
  invalidDocument,
  fileTooLarge,
  fileReadFailed,
  unsupportedMediaType,
  invalidResponse,
  importBlocked,
  stalePreview,
  unexpected,
}

final class PersonalImportException implements Exception {
  const PersonalImportException(this.failure);

  final PersonalImportFailure failure;
}
