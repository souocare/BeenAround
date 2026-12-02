import '../domain/personal_import_failure.dart';
import '../domain/personal_import_preview.dart';
import '../domain/personal_import_summary.dart';

enum PersonalImportPhase {
  idle,
  selecting,
  ready,
  analyzing,
  preview,
  importing,
  completed,
  failure,
  invalidated,
}

final class PersonalImportState {
  const PersonalImportState({
    this.phase = PersonalImportPhase.idle,
    this.filename,
    this.fileSizeBytes,
    this.includePreferences = false,
    this.preview,
    this.result,
    this.failure,
    this.requiresReanalysis = false,
  });

  final PersonalImportPhase phase;

  final String? filename;
  final int? fileSizeBytes;

  final bool includePreferences;

  final PersonalImportPreview? preview;
  final PersonalImportSummary? result;
  final PersonalImportFailure? failure;

  /// A previous confirmation may have reached the server.
  ///
  /// The document must be analyzed again before another confirmation.
  final bool requiresReanalysis;

  bool get hasFile => filename != null && fileSizeBytes != null;

  bool get isSelecting => phase == PersonalImportPhase.selecting;

  bool get isAnalyzing => phase == PersonalImportPhase.analyzing;

  bool get isImporting => phase == PersonalImportPhase.importing;

  bool get isBusy => isSelecting || isAnalyzing || isImporting;

  bool get isCompleted => phase == PersonalImportPhase.completed;

  bool get isInvalidated => phase == PersonalImportPhase.invalidated;

  bool get hasFailure => phase == PersonalImportPhase.failure;

  bool get hasPreview => phase == PersonalImportPhase.preview;

  bool get isUpToDate =>
      hasPreview && preview?.canImport == true && preview?.hasChanges == false;

  bool get canSelectFile => !isBusy && !isInvalidated && !isCompleted;

  bool get canChangeOptions => canSelectFile;

  bool get canAnalyze => hasFile && !isBusy && !isInvalidated && !isCompleted;

  bool get canConfirm =>
      hasPreview &&
      hasFile &&
      !requiresReanalysis &&
      preview?.canConfirm == true &&
      preview?.includePreferences == includePreferences;
}
