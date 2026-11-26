import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';
import '../domain/continent_assignment.dart';
import '../domain/continent_assignments_failure.dart';
import '../domain/continent_assignments_repository.dart';
import 'continent_assignments_state.dart';

class ContinentAssignmentsCubit extends Cubit<ContinentAssignmentsState> {
  ContinentAssignmentsCubit({
    required ContinentAssignmentsRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _observedSessionGeneration = authCubit.sessionGeneration,
       super(const ContinentAssignmentsState()) {
    _authSubscription = _authCubit.stream.listen(_onAuthStateChanged);
  }

  final ContinentAssignmentsRepository _repository;
  final AuthCubit _authCubit;

  late final StreamSubscription<AuthState> _authSubscription;

  int _observedSessionGeneration;
  int _requestGeneration = 0;

  bool _operationInProgress = false;

  void _onAuthStateChanged(AuthState authState) {
    if (isClosed) return;

    final currentGeneration = _authCubit.sessionGeneration;

    if (currentGeneration != _observedSessionGeneration) {
      _observedSessionGeneration = currentGeneration;
      clear();
      return;
    }

    if (!authState.isAuthenticated || authState.user == null) {
      clear();
    }
  }

  bool _hasValidAuthentication() {
    if (isClosed) return false;

    final authState = _authCubit.state;
    final currentGeneration = _authCubit.sessionGeneration;

    if (currentGeneration != _observedSessionGeneration ||
        !authState.isAuthenticated ||
        authState.user == null) {
      _observedSessionGeneration = currentGeneration;
      clear();
      return false;
    }

    return true;
  }

  bool _isCurrent({
    required int requestGeneration,
    required int sessionGeneration,
    required String userId,
  }) {
    if (isClosed || requestGeneration != _requestGeneration) {
      return false;
    }

    if (_authCubit.sessionGeneration != sessionGeneration) {
      return false;
    }

    final authState = _authCubit.state;

    return authState.isAuthenticated &&
        authState.user != null &&
        authState.user!.id == userId;
  }

  /// Clears authenticated data and invalidates pending operations.
  void clear() {
    if (isClosed) return;

    ++_requestGeneration;

    _operationInProgress = false;

    emit(const ContinentAssignmentsState());
  }

  /// Loads the authenticated user's configurable continent assignments.
  Future<void> loadAssignments() async {
    if (!_hasValidAuthentication() || _operationInProgress) {
      return;
    }

    final userId = _authCubit.state.user!.id;
    final sessionGeneration = _authCubit.sessionGeneration;
    final requestGeneration = ++_requestGeneration;

    _operationInProgress = true;

    emit(
      ContinentAssignmentsState(
        phase: ContinentAssignmentsPhase.loading,
        assignments: state.assignments,
      ),
    );

    try {
      final assignments = await _repository.getAssignments();

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        ContinentAssignmentsState(
          phase: ContinentAssignmentsPhase.ready,
          assignments: List.unmodifiable(assignments),
        ),
      );
    } on ContinentAssignmentsException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        ContinentAssignmentsState(
          phase: ContinentAssignmentsPhase.failure,
          assignments: state.assignments,
          failure: error.failure,
        ),
      );
    } catch (_) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        ContinentAssignmentsState(
          phase: ContinentAssignmentsPhase.failure,
          assignments: state.assignments,
          failure: ContinentAssignmentsFailure.unexpected,
        ),
      );
    } finally {
      if (requestGeneration == _requestGeneration) {
        _operationInProgress = false;
      }
    }
  }

  /// Updates the user's continent assignment for a configurable country.
  Future<void> setAssignment({
    required String countryCode,
    required String continent,
  }) {
    return _mutateAssignment(
      countryCode: countryCode,
      requestedContinent: continent,
      operation: () => _repository.setAssignment(
        countryCode: countryCode,
        continent: continent,
      ),
    );
  }

  /// Restores a country's default continent.
  Future<void> resetAssignment({required String countryCode}) {
    return _mutateAssignment(
      countryCode: countryCode,
      operation: () => _repository.resetAssignment(countryCode: countryCode),
    );
  }

  Future<void> _mutateAssignment({
    required String countryCode,
    required Future<ContinentAssignment> Function() operation,
    String? requestedContinent,
  }) async {
    if (!_hasValidAuthentication() ||
        _operationInProgress ||
        state.phase != ContinentAssignmentsPhase.ready) {
      return;
    }

    final currentAssignment = state.assignmentFor(countryCode);

    if (currentAssignment == null) {
      return;
    }

    // Avoid unnecessary requests when the confirmed value is unchanged.
    if (requestedContinent != null &&
        requestedContinent == currentAssignment.effectiveContinent) {
      return;
    }

    // Resetting an already-default assignment requires no request.
    if (requestedContinent == null && !currentAssignment.isOverridden) {
      return;
    }

    final previousAssignments = state.assignments;

    final userId = _authCubit.state.user!.id;
    final sessionGeneration = _authCubit.sessionGeneration;
    final requestGeneration = ++_requestGeneration;

    _operationInProgress = true;

    emit(
      ContinentAssignmentsState(
        phase: ContinentAssignmentsPhase.ready,
        assignments: previousAssignments,
        isSaving: true,
        savingCountryCode: countryCode,
      ),
    );

    try {
      final updated = await operation();

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      if (updated.countryCode != countryCode) {
        throw const FormatException(
          'Server returned an assignment for another country.',
        );
      }

      final updatedAssignments = [
        for (final assignment in previousAssignments)
          if (assignment.countryCode == countryCode) updated else assignment,
      ];

      emit(
        ContinentAssignmentsState(
          phase: ContinentAssignmentsPhase.ready,
          assignments: List.unmodifiable(updatedAssignments),
        ),
      );
    } on ContinentAssignmentsException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        ContinentAssignmentsState(
          phase: ContinentAssignmentsPhase.ready,
          assignments: previousAssignments,
          actionFailure: error.failure,
        ),
      );
    } catch (_) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        ContinentAssignmentsState(
          phase: ContinentAssignmentsPhase.ready,
          assignments: previousAssignments,
          actionFailure: ContinentAssignmentsFailure.unexpected,
        ),
      );
    } finally {
      if (requestGeneration == _requestGeneration) {
        _operationInProgress = false;
      }
    }
  }

  @override
  Future<void> close() async {
    ++_requestGeneration;

    final cancelSubscription = _authSubscription.cancel();

    await super.close();

    await cancelSubscription;
  }
}
