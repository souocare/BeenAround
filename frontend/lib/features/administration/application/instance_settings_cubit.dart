import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';
import '../domain/administration_failure.dart';
import '../domain/instance_settings.dart';
import '../domain/instance_settings_draft.dart';
import '../domain/instance_settings_failure.dart';
import '../domain/instance_settings_repository.dart';
import 'instance_settings_state.dart';

/// Manages persistent instance configuration for an administrator session.
///
/// The last server-confirmed snapshot is kept separately from local edits.
/// Only normalized, validated changes are submitted to the backend.
///
/// Administrative data and pending operation results must never cross
/// authentication session boundaries.
class InstanceSettingsCubit extends Cubit<InstanceSettingsState> {
  InstanceSettingsCubit({
    required InstanceSettingsRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _sessionGeneration = authCubit.sessionGeneration,
       _userId = authCubit.state.user?.id,
       super(const InstanceSettingsState()) {
    _authSubscription = _authCubit.stream.listen(_onAuthStateChanged);
  }

  final InstanceSettingsRepository _repository;
  final AuthCubit _authCubit;

  /// Authentication session that owns this Cubit.
  final int _sessionGeneration;
  final String? _userId;

  late final StreamSubscription<AuthState> _authSubscription;

  /// Invalidates results from previous operations.
  int _operationGeneration = 0;

  bool _operationInProgress = false;

  /// Once the owning administrator session becomes invalid, this Cubit
  /// cannot be reused by another session.
  bool _sessionInvalidated = false;

  bool _matchesAdministrationSession(AuthState authState) {
    final user = authState.user;

    return !_sessionInvalidated &&
        !_authCubit.isClosed &&
        _authCubit.sessionGeneration == _sessionGeneration &&
        authState.isAuthenticated &&
        user != null &&
        user.isAdmin &&
        user.id == _userId;
  }

  void _onAuthStateChanged(AuthState authState) {
    if (isClosed) return;

    if (!_matchesAdministrationSession(authState)) {
      _invalidateSession();
    }
  }

  void _invalidateSession() {
    _sessionInvalidated = true;
    clear();
  }

  /// Checks authorization before starting an operation or editing data.
  bool _hasValidAdministrationSession() {
    if (isClosed) return false;

    if (state.isAccessDenied) {
      return false;
    }

    if (!_matchesAdministrationSession(_authCubit.state)) {
      _invalidateSession();
      return false;
    }

    return true;
  }

  /// Checks whether a completed operation still belongs to this Cubit
  /// and its original administrator session.
  bool _isCurrent(int operationGeneration) {
    if (isClosed || operationGeneration != _operationGeneration) {
      return false;
    }

    return _hasValidAdministrationSession();
  }

  /// Clears administrative data and invalidates pending responses.
  ///
  /// This does not cancel requests already sent to the backend.
  void clear() {
    if (isClosed) return;

    ++_operationGeneration;
    _operationInProgress = false;

    emit(const InstanceSettingsState());
  }

  /// Loads instance settings or retries a failed initial load.
  ///
  /// A loaded form is never replaced by an accidental additional load.
  Future<void> loadSettings() async {
    if (!_hasValidAdministrationSession() ||
        _operationInProgress ||
        state.isAccessDenied ||
        state.hasSettings) {
      return;
    }

    final operationGeneration = ++_operationGeneration;

    _operationInProgress = true;

    emit(const InstanceSettingsState(phase: InstanceSettingsPhase.loading));

    try {
      final settings = await _repository.getSettings();

      if (!_isCurrent(operationGeneration)) {
        return;
      }

      _emitConfirmedSettings(settings);
    } on AdministrationException catch (error) {
      if (!_isCurrent(operationGeneration)) {
        return;
      }

      _emitAdministrationFailure(failure: error.failure, duringSave: false);
    } catch (_) {
      if (!_isCurrent(operationGeneration)) {
        return;
      }

      _emitAdministrationFailure(
        failure: AdministrationFailure.unexpected,
        duringSave: false,
      );
    } finally {
      if (operationGeneration == _operationGeneration) {
        _operationInProgress = false;
      }
    }
  }

  /// Updates the raw editable instance name.
  void updateName(String value) {
    _editDraft((draft) => draft.copyWith(instanceName: value));
  }

  /// Updates the raw editable instance description.
  void updateDescription(String value) {
    _editDraft((draft) => draft.copyWith(instanceDescription: value));
  }

  /// Updates the local public registration policy.
  ///
  /// No server-side change occurs until the draft is saved.
  void updatePublicRegistration(bool value) {
    _editDraft((draft) => draft.copyWith(allowPublicRegistration: value));
  }

  /// Applies a local edit without modifying the confirmed snapshot.
  ///
  /// Editing clears recoverable save errors.
  void _editDraft(InstanceSettingsDraft Function(InstanceSettingsDraft) edit) {
    if (!_hasValidAdministrationSession() ||
        _operationInProgress ||
        !state.canEdit) {
      return;
    }

    final current = state.draft!;
    final updated = edit(current);

    if (updated.instanceName == current.instanceName &&
        updated.instanceDescription == current.instanceDescription &&
        updated.allowPublicRegistration == current.allowPublicRegistration) {
      return;
    }

    emit(
      InstanceSettingsState(
        phase: InstanceSettingsPhase.ready,
        settings: state.settings,
        draft: updated,
      ),
    );
  }

  /// Restores the last confirmed settings without a network request.
  void discardChanges() {
    if (!_hasValidAdministrationSession() ||
        _operationInProgress ||
        !state.canEdit) {
      return;
    }

    _emitConfirmedSettings(state.settings!);
  }

  /// Saves only normalized fields that differ from the confirmed snapshot.
  ///
  /// Enabling public registration requires explicit confirmation.
  ///
  /// Returns true only when the server confirms the update and the
  /// original administrator session is still valid.
  ///
  /// A false result does not necessarily mean the backend rejected the
  /// mutation: the owning session may have changed during the request.
  Future<bool> saveChanges({bool confirmPublicRegistration = false}) async {
    if (!_hasValidAdministrationSession() ||
        _operationInProgress ||
        !state.canSave) {
      return false;
    }

    if (state.requiresRegistrationConfirmation && !confirmPublicRegistration) {
      return false;
    }

    final original = state.settings!;
    final draft = state.draft!;
    final request = draft.toUpdateRequest(original);

    if (request.isEmpty) {
      return false;
    }

    final operationGeneration = ++_operationGeneration;

    _operationInProgress = true;

    emit(
      InstanceSettingsState(
        phase: InstanceSettingsPhase.saving,
        settings: original,
        draft: draft,
      ),
    );

    try {
      final updated = await _repository.updateSettings(request);

      if (!_isCurrent(operationGeneration)) {
        return false;
      }

      // Never assume that the submitted draft is the persisted result.
      // The complete backend response becomes the new reference snapshot.
      _emitConfirmedSettings(updated);

      return true;
    } on InstanceSettingsException catch (error) {
      if (!_isCurrent(operationGeneration)) {
        return false;
      }

      emit(
        InstanceSettingsState(
          phase: InstanceSettingsPhase.saveFailure,
          settings: original,
          draft: draft,
          settingsFailure: error.failure,
        ),
      );

      return false;
    } on AdministrationException catch (error) {
      if (!_isCurrent(operationGeneration)) {
        return false;
      }

      _emitAdministrationFailure(failure: error.failure, duringSave: true);

      return false;
    } catch (_) {
      if (!_isCurrent(operationGeneration)) {
        return false;
      }

      _emitAdministrationFailure(
        failure: AdministrationFailure.unexpected,
        duringSave: true,
      );

      return false;
    } finally {
      if (operationGeneration == _operationGeneration) {
        _operationInProgress = false;
      }
    }
  }

  /// Replaces the confirmed snapshot and resets the editable draft.
  void _emitConfirmedSettings(InstanceSettings settings) {
    emit(
      InstanceSettingsState(
        phase: InstanceSettingsPhase.ready,
        settings: settings,
        draft: InstanceSettingsDraft.fromSettings(settings),
      ),
    );
  }

  /// Authorization failures discard all administrative information.
  ///
  /// Recoverable save failures preserve the confirmed snapshot and draft.
  void _emitAdministrationFailure({
    required AdministrationFailure failure,
    required bool duringSave,
  }) {
    switch (failure) {
      case AdministrationFailure.unauthorized:
        _sessionInvalidated = true;
        emit(
          const InstanceSettingsState(
            phase: InstanceSettingsPhase.unauthorized,
            administrationFailure: AdministrationFailure.unauthorized,
          ),
        );

      case AdministrationFailure.forbidden:
        _sessionInvalidated = true;
        emit(
          const InstanceSettingsState(
            phase: InstanceSettingsPhase.forbidden,
            administrationFailure: AdministrationFailure.forbidden,
          ),
        );

      case AdministrationFailure.unavailable:
      case AdministrationFailure.unexpected:
        emit(
          InstanceSettingsState(
            phase: duringSave
                ? InstanceSettingsPhase.saveFailure
                : InstanceSettingsPhase.loadFailure,
            settings: duringSave ? state.settings : null,
            draft: duringSave ? state.draft : null,
            administrationFailure: failure,
          ),
        );
    }
  }

  @override
  Future<void> close() async {
    ++_operationGeneration;

    final subscriptionCancellation = _authSubscription.cancel();

    await super.close();
    await subscriptionCancellation;
  }
}
