import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';
import '../domain/personal_import_failure.dart';
import '../domain/personal_import_file.dart';
import '../domain/personal_import_file_picker.dart';
import '../domain/personal_import_repository.dart';
import 'personal_import_state.dart';

final class PersonalImportCubit extends Cubit<PersonalImportState> {
  PersonalImportCubit({
    required PersonalImportRepository repository,
    required PersonalImportFilePicker filePicker,
    required AuthCubit authCubit,
  }) : this._(repository, filePicker, authCubit);

  PersonalImportCubit._(this._repository, this._filePicker, this._authCubit)
    : _sessionGeneration = _authCubit.sessionGeneration,
      _userId = _authCubit.state.user?.id,
      super(const PersonalImportState()) {
    _authSubscription = _authCubit.stream.listen(
      _onAuthStateChanged,
      onDone: invalidate,
    );

    if (!_hasCurrentSession) {
      invalidate();
    }
  }

  final PersonalImportRepository _repository;
  final PersonalImportFilePicker _filePicker;
  final AuthCubit _authCubit;

  final int _sessionGeneration;
  final String? _userId;

  late final StreamSubscription<AuthState> _authSubscription;

  PersonalImportFile? _file;
  bool _hasAttemptedImport = false;

  /// Whether a confirmation request may have modified server-side data.
  ///
  /// A failed response does not necessarily mean that the server
  /// failed to commit the import.
  bool get hasAttemptedImport => _hasAttemptedImport;

  int _operationGeneration = 0;
  bool _isClosing = false;

  bool get _hasCurrentSession {
    if (isClosed ||
        _isClosing ||
        _authCubit.isClosed ||
        _userId == null ||
        _authCubit.sessionGeneration != _sessionGeneration) {
      return false;
    }

    final authState = _authCubit.state;

    return authState.isAuthenticated && authState.user?.id == _userId;
  }

  void _onAuthStateChanged(AuthState authState) {
    if (!_hasCurrentSession) {
      invalidate();
    }
  }

  bool _isCurrent(int operationGeneration) {
    return _hasCurrentSession &&
        !state.isInvalidated &&
        operationGeneration == _operationGeneration;
  }

  bool _ensureCurrentSession() {
    if (_hasCurrentSession && !state.isInvalidated) {
      return true;
    }

    invalidate();

    return false;
  }

  void invalidate() {
    if (isClosed || _isClosing || state.isInvalidated) {
      return;
    }

    ++_operationGeneration;

    _file = null;

    emit(const PersonalImportState(phase: PersonalImportPhase.invalidated));
  }

  PersonalImportState _fileState({
    required PersonalImportPhase phase,
    required bool includePreferences,
    PersonalImportFailure? failure,
    bool requiresReanalysis = false,
  }) {
    return PersonalImportState(
      phase: phase,
      filename: _file?.filename,
      fileSizeBytes: _file?.sizeBytes,
      includePreferences: includePreferences,
      failure: failure,
      requiresReanalysis: requiresReanalysis,
    );
  }

  Future<void> selectFile() async {
    if (!state.canSelectFile || !_ensureCurrentSession()) {
      return;
    }

    final previousState = state;
    final operationGeneration = ++_operationGeneration;

    emit(
      _fileState(
        phase: PersonalImportPhase.selecting,
        includePreferences: previousState.includePreferences,
        requiresReanalysis: previousState.requiresReanalysis,
      ),
    );

    try {
      final selected = await _filePicker.pickFile();

      if (!_isCurrent(operationGeneration)) {
        return;
      }

      if (selected == null) {
        emit(previousState);

        return;
      }

      if (selected.sizeBytes > PersonalImportFile.maxSizeBytes) {
        throw const PersonalImportException(PersonalImportFailure.fileTooLarge);
      }

      if (selected.bytes.isEmpty) {
        throw const PersonalImportException(
          PersonalImportFailure.invalidDocument,
        );
      }

      _file = selected;

      emit(
        _fileState(
          phase: PersonalImportPhase.ready,
          includePreferences: previousState.includePreferences,
        ),
      );
    } on PersonalImportException catch (error) {
      _handleFailure(
        operationGeneration,
        error.failure,
        requiresReanalysis: previousState.requiresReanalysis,
      );
    } catch (_) {
      _handleFailure(
        operationGeneration,
        PersonalImportFailure.fileReadFailed,
        requiresReanalysis: previousState.requiresReanalysis,
      );
    }
  }

  void clearFile() {
    if (!state.canSelectFile || !_ensureCurrentSession()) {
      return;
    }

    ++_operationGeneration;

    _file = null;

    emit(PersonalImportState(includePreferences: state.includePreferences));
  }

  void setIncludePreferences(bool value) {
    if (!state.canChangeOptions ||
        value == state.includePreferences ||
        !_ensureCurrentSession()) {
      return;
    }

    ++_operationGeneration;

    emit(
      _fileState(
        phase: _file == null
            ? PersonalImportPhase.idle
            : PersonalImportPhase.ready,
        includePreferences: value,
        requiresReanalysis: state.requiresReanalysis,
      ),
    );
  }

  Future<void> analyzeFile() async {
    if (!state.canAnalyze || !_ensureCurrentSession()) {
      return;
    }

    final file = _file;

    if (file == null) {
      return;
    }

    final includePreferences = state.includePreferences;
    final requiresReanalysis = state.requiresReanalysis;
    final operationGeneration = ++_operationGeneration;

    emit(
      _fileState(
        phase: PersonalImportPhase.analyzing,
        includePreferences: includePreferences,
        requiresReanalysis: requiresReanalysis,
      ),
    );

    try {
      final preview = await _repository.previewPersonalImport(
        file: file,
        includePreferences: includePreferences,
      );

      if (!_isCurrent(operationGeneration)) {
        return;
      }

      if (preview.includePreferences != includePreferences) {
        throw const PersonalImportException(
          PersonalImportFailure.invalidResponse,
        );
      }

      emit(
        PersonalImportState(
          phase: PersonalImportPhase.preview,
          filename: file.filename,
          fileSizeBytes: file.sizeBytes,
          includePreferences: includePreferences,
          preview: preview,
        ),
      );
    } on PersonalImportException catch (error) {
      _handleFailure(
        operationGeneration,
        error.failure,
        requiresReanalysis: requiresReanalysis,
      );
    } catch (_) {
      _handleFailure(
        operationGeneration,
        PersonalImportFailure.unexpected,
        requiresReanalysis: requiresReanalysis,
      );
    }
  }

  Future<void> confirmImport() async {
    if (!state.canConfirm || !_ensureCurrentSession()) {
      return;
    }

    final file = _file;
    final preview = state.preview;
    final previewToken = preview?.previewToken;

    if (file == null || preview == null || previewToken == null) {
      return;
    }

    final includePreferences = state.includePreferences;
    final operationGeneration = ++_operationGeneration;

    _hasAttemptedImport = true;

    emit(
      _fileState(
        phase: PersonalImportPhase.importing,
        includePreferences: includePreferences,
      ),
    );

    try {
      final result = await _repository.importPersonalData(
        file: file,
        includePreferences: includePreferences,
        previewToken: previewToken,
      );

      if (!_isCurrent(operationGeneration)) {
        return;
      }

      _file = null;

      emit(
        PersonalImportState(
          phase: PersonalImportPhase.completed,
          includePreferences: includePreferences,
          result: result,
        ),
      );
    } on PersonalImportException catch (error) {
      _handleFailure(
        operationGeneration,
        error.failure,
        requiresReanalysis: true,
      );
    } catch (_) {
      _handleFailure(
        operationGeneration,
        PersonalImportFailure.unexpected,
        requiresReanalysis: true,
      );
    }
  }

  void _handleFailure(
    int operationGeneration,
    PersonalImportFailure failure, {
    bool requiresReanalysis = false,
  }) {
    if (!_isCurrent(operationGeneration)) {
      return;
    }

    if (failure == PersonalImportFailure.unauthorized) {
      invalidate();

      return;
    }

    emit(
      _fileState(
        phase: PersonalImportPhase.failure,
        includePreferences: state.includePreferences,
        failure: failure,
        requiresReanalysis: requiresReanalysis,
      ),
    );
  }

  @override
  Future<void> close() async {
    _isClosing = true;

    ++_operationGeneration;

    _file = null;

    await _authSubscription.cancel();

    await super.close();
  }
}
