import 'personal_export_file.dart';

enum PersonalExportFailure {
  unauthorized,
  unavailable,
  invalidResponse,
  deliveryFailed,
  unexpected,
}

class PersonalExportException implements Exception {
  const PersonalExportException(this.failure);

  final PersonalExportFailure failure;
}

abstract interface class PersonalExportRepository {
  Future<PersonalExportFile> exportPersonalData();
}
