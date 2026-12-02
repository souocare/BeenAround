import 'dart:async';
import 'dart:typed_data';

import 'package:beenaround/features/account/application/personal_import_cubit.dart';
import 'package:beenaround/features/account/application/personal_import_state.dart';
import 'package:beenaround/features/account/domain/personal_import_failure.dart';
import 'package:beenaround/features/account/domain/personal_import_file.dart';
import 'package:beenaround/features/account/domain/personal_import_file_picker.dart';
import 'package:beenaround/features/account/domain/personal_import_preview.dart';
import 'package:beenaround/features/account/domain/personal_import_repository.dart';
import 'package:beenaround/features/account/domain/personal_import_summary.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'change_password_cubit_test.dart' show FakeSessionRepository, testUser;

final previewToken = List.filled(64, 'a').join();

const emptyCounts = PersonalImportRecordCounts(
  newCount: 0,
  unchangedCount: 0,
  conflictCount: 0,
);

const importSummary = PersonalImportSummary(
  countryVisits: PersonalImportRecordCounts(
    newCount: 1,
    unchangedCount: 0,
    conflictCount: 0,
  ),
  cityVisits: emptyCounts,
  flights: emptyCounts,
  trips: emptyCounts,
  residences: emptyCounts,
  wishlistEntries: emptyCounts,
  newRecords: 1,
  unchangedRecords: 0,
  conflictingRecords: 0,
  newAssociations: 0,
  unchangedAssociations: 0,
  preferencesChanged: false,
  continentOverridesChanged: 0,
);

PersonalImportFile createImportFile() {
  return PersonalImportFile(
    bytes: Uint8List.fromList([123, 125]),
    filename: 'beenaround-export.json',
  );
}

PersonalImportPreview createPreview({bool includePreferences = false}) {
  return PersonalImportPreview(
    canImport: true,
    hasChanges: true,
    includePreferences: includePreferences,
    summary: importSummary,
    catalogIssues: [],
    conflicts: [],
    warnings: [],
    previewToken: previewToken,
  );
}

class FakePersonalImportFilePicker implements PersonalImportFilePicker {
  PersonalImportFile? selectedFile;

  @override
  Future<PersonalImportFile?> pickFile() async => selectedFile;
}

class FakePersonalImportRepository implements PersonalImportRepository {
  int previewCalls = 0;
  int importCalls = 0;

  PersonalImportFile? previewedFile;
  PersonalImportFile? importedFile;

  bool? previewedIncludePreferences;
  bool? importedIncludePreferences;

  String? receivedPreviewToken;

  Future<PersonalImportPreview> Function(bool includePreferences)? onPreview;

  Future<PersonalImportSummary> Function()? onImport;

  @override
  Future<PersonalImportPreview> previewPersonalImport({
    required PersonalImportFile file,
    required bool includePreferences,
  }) async {
    previewCalls++;
    previewedFile = file;
    previewedIncludePreferences = includePreferences;

    final handler = onPreview;

    if (handler != null) {
      return handler(includePreferences);
    }

    return createPreview(includePreferences: includePreferences);
  }

  @override
  Future<PersonalImportSummary> importPersonalData({
    required PersonalImportFile file,
    required bool includePreferences,
    required String previewToken,
  }) async {
    importCalls++;
    importedFile = file;
    importedIncludePreferences = includePreferences;
    receivedPreviewToken = previewToken;

    final handler = onImport;

    if (handler != null) {
      return handler();
    }

    return importSummary;
  }
}

void main() {
  late AuthCubit authCubit;
  late FakePersonalImportRepository repository;
  late FakePersonalImportFilePicker filePicker;
  late PersonalImportCubit cubit;

  setUp(() async {
    repository = FakePersonalImportRepository();

    filePicker = FakePersonalImportFilePicker()
      ..selectedFile = createImportFile();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    cubit = PersonalImportCubit(
      repository: repository,
      filePicker: filePicker,
      authCubit: authCubit,
    );
  });

  tearDown(() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }

    await authCubit.close();
  });

  test('selects, analyzes and confirms the same original document', () async {
    expect(cubit.state.canConfirm, isFalse);
    expect(cubit.state.includePreferences, isFalse);

    await cubit.confirmImport();

    expect(repository.importCalls, 0);

    await cubit.selectFile();

    expect(cubit.state.phase, PersonalImportPhase.ready);
    expect(cubit.state.hasFile, isTrue);
    expect(cubit.state.canAnalyze, isTrue);
    expect(cubit.state.canConfirm, isFalse);

    await cubit.analyzeFile();

    expect(cubit.state.phase, PersonalImportPhase.preview);
    expect(cubit.state.canConfirm, isTrue);
    expect(repository.previewCalls, 1);
    expect(repository.importCalls, 0);

    await cubit.confirmImport();

    expect(repository.importCalls, 1);
    expect(repository.previewedFile, same(filePicker.selectedFile));
    expect(repository.importedFile, same(repository.previewedFile));
    expect(repository.receivedPreviewToken, previewToken);
    expect(repository.importedIncludePreferences, isFalse);

    expect(cubit.state.isCompleted, isTrue);
    expect(cubit.state.result, same(importSummary));
    expect(cubit.state.hasFile, isFalse);
    expect(cubit.hasAttemptedImport, isTrue);
  });

  test('changing import options invalidates the previous preview', () async {
    await cubit.selectFile();
    await cubit.analyzeFile();

    expect(cubit.state.canConfirm, isTrue);

    cubit.setIncludePreferences(true);

    expect(cubit.state.includePreferences, isTrue);
    expect(cubit.state.hasFile, isTrue);
    expect(cubit.state.preview, isNull);
    expect(cubit.state.canConfirm, isFalse);

    await cubit.confirmImport();

    expect(repository.importCalls, 0);

    await cubit.analyzeFile();

    expect(repository.previewCalls, 2);
    expect(repository.previewedIncludePreferences, isTrue);
    expect(cubit.state.canConfirm, isTrue);

    await cubit.confirmImport();

    expect(repository.importedIncludePreferences, isTrue);
    expect(cubit.state.isCompleted, isTrue);
  });

  test('requires a new preview after a failed confirmation', () async {
    repository.onImport = () async {
      throw const PersonalImportException(PersonalImportFailure.stalePreview);
    };

    await cubit.selectFile();
    await cubit.analyzeFile();
    await cubit.confirmImport();

    expect(cubit.state.hasFailure, isTrue);
    expect(cubit.state.failure, PersonalImportFailure.stalePreview);
    expect(cubit.state.requiresReanalysis, isTrue);
    expect(cubit.state.canConfirm, isFalse);
    expect(cubit.state.hasFile, isTrue);
    expect(cubit.hasAttemptedImport, isTrue);

    await cubit.confirmImport();

    expect(repository.importCalls, 1);

    repository.onImport = null;

    await cubit.analyzeFile();

    expect(repository.previewCalls, 2);
    expect(cubit.state.requiresReanalysis, isFalse);
    expect(cubit.state.canConfirm, isTrue);

    await cubit.confirmImport();

    expect(repository.importCalls, 2);
    expect(cubit.state.isCompleted, isTrue);
  });

  test('discards a late confirmation after session invalidation', () async {
    final pending = Completer<PersonalImportSummary>();

    repository.onImport = () => pending.future;

    await cubit.selectFile();
    await cubit.analyzeFile();

    final operation = cubit.confirmImport();

    expect(cubit.state.isImporting, isTrue);
    expect(cubit.hasAttemptedImport, isTrue);

    // A second confirmation must not start another request.
    await cubit.confirmImport();

    expect(repository.importCalls, 1);

    await authCubit.invalidateSession(
      expectedGeneration: authCubit.sessionGeneration,
    );

    pending.complete(importSummary);

    await operation;

    expect(cubit.state.isInvalidated, isTrue);
    expect(cubit.state.hasFile, isFalse);
    expect(cubit.state.preview, isNull);
    expect(cubit.state.result, isNull);

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    await cubit.selectFile();
    await cubit.analyzeFile();
    await cubit.confirmImport();

    expect(repository.previewCalls, 1);
    expect(repository.importCalls, 1);
    expect(cubit.state.isInvalidated, isTrue);
  });
}
