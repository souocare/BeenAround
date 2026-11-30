import '../domain/personal_export_repository.dart';

enum PersonalExportPhase {
  idle,
  downloading,
  delivering,
  completed,
  failure,
  invalidated,
}

class PersonalExportState {
  const PersonalExportState({
    this.phase = PersonalExportPhase.idle,
    this.failure,
  });

  final PersonalExportPhase phase;
  final PersonalExportFailure? failure;

  bool get isDownloading => phase == PersonalExportPhase.downloading;

  bool get isDelivering => phase == PersonalExportPhase.delivering;

  bool get isBusy => isDownloading || isDelivering;

  bool get isCompleted => phase == PersonalExportPhase.completed;

  bool get hasFailure => phase == PersonalExportPhase.failure;

  bool get isInvalidated => phase == PersonalExportPhase.invalidated;

  bool get canExport => !isBusy && !isInvalidated;
}
