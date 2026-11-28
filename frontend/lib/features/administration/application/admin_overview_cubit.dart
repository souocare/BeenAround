import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';
import '../domain/admin_overview.dart';
import '../domain/administration_failure.dart';
import '../domain/administration_repository.dart';
import 'admin_overview_state.dart';

/// Manages the administrative overview for the current authenticated session.
///
/// Administrative data is never reused across authentication sessions.
/// Every completed request is checked against the session that started it.
///
/// Previously confirmed data may be retained during a refresh, provided
/// the current authenticated administrator session remains valid.
class AdminOverviewCubit extends Cubit<AdminOverviewState> {
  AdminOverviewCubit({
    required AdministrationRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _observedSessionGeneration = authCubit.sessionGeneration,
       super(const AdminOverviewState()) {
    _authSubscription = _authCubit.stream.listen(_onAuthStateChanged);
  }

  final AdministrationRepository _repository;
  final AuthCubit _authCubit;

  late final StreamSubscription<AuthState> _authSubscription;

  int _observedSessionGeneration;

  /// Invalidates results from older requests.
  int _requestGeneration = 0;

  bool _operationInProgress = false;

  /// Reacts to authentication and authorization changes.
  void _onAuthStateChanged(AuthState authState) {
    if (isClosed) return;

    final currentGeneration = _authCubit.sessionGeneration;

    if (currentGeneration != _observedSessionGeneration) {
      _observedSessionGeneration = currentGeneration;
      clear();
      return;
    }

    if (!authState.isAuthenticated ||
        authState.user == null ||
        !authState.user!.isAdmin) {
      clear();
    }
  }

  /// Returns whether the current session is authenticated as administrator.
  ///
  /// Any invalid or changed session clears previously loaded data.
  bool _hasValidAdministrationSession() {
    if (isClosed) return false;

    final authState = _authCubit.state;
    final currentGeneration = _authCubit.sessionGeneration;

    if (currentGeneration != _observedSessionGeneration ||
        !authState.isAuthenticated ||
        authState.user == null ||
        !authState.user!.isAdmin) {
      _observedSessionGeneration = currentGeneration;
      clear();
      return false;
    }

    return true;
  }

  /// Verifies that a completed request still belongs to the same
  /// authenticated administrator and the latest active request.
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
    final user = authState.user;

    return authState.isAuthenticated &&
        user != null &&
        user.isAdmin &&
        user.id == userId;
  }

  /// Clears all administrative data and invalidates pending requests.
  void clear() {
    if (isClosed) return;

    ++_requestGeneration;

    _operationInProgress = false;

    emit(const AdminOverviewState());
  }

  /// Loads or refreshes the overview for the current administrator.
  ///
  /// Refreshes retain the last confirmed overview for the current session.
  /// Authorization failures always discard previously loaded information.
  Future<void> loadOverview() async {
    if (!_hasValidAdministrationSession()) {
      return;
    }

    if (_operationInProgress) {
      return;
    }

    // Authorization failures are terminal for this Cubit's lifetime.
    // The backend remains authoritative for administrative permissions.
    if (state.isAccessDenied) {
      return;
    }

    final userId = _authCubit.state.user!.id;
    final sessionGeneration = _authCubit.sessionGeneration;
    final requestGeneration = ++_requestGeneration;

    final previousOverview = state.hasOverview ? state.overview : null;

    _operationInProgress = true;

    if (previousOverview == null) {
      emit(const AdminOverviewState(phase: AdminOverviewPhase.loading));
    } else {
      emit(
        AdminOverviewState(
          phase: AdminOverviewPhase.refreshing,
          overview: previousOverview,
        ),
      );
    }

    try {
      final overview = await _repository.getOverview();

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        AdminOverviewState(phase: AdminOverviewPhase.ready, overview: overview),
      );
    } on AdministrationException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      _emitFailure(failure: error.failure, previousOverview: previousOverview);
    } catch (_) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      _emitFailure(
        failure: AdministrationFailure.unexpected,
        previousOverview: previousOverview,
      );
    } finally {
      if (requestGeneration == _requestGeneration) {
        _operationInProgress = false;
      }
    }
  }

  /// Handles failures after the request's session has been validated.
  ///
  /// Authorization failures discard all data. Recoverable refresh failures
  /// retain the last confirmed overview from the current session.
  void _emitFailure({
    required AdministrationFailure failure,
    required AdminOverview? previousOverview,
  }) {
    switch (failure) {
      case AdministrationFailure.unauthorized:
        emit(
          const AdminOverviewState(
            phase: AdminOverviewPhase.unauthorized,
            failure: AdministrationFailure.unauthorized,
          ),
        );

      case AdministrationFailure.forbidden:
        emit(
          const AdminOverviewState(
            phase: AdminOverviewPhase.forbidden,
            failure: AdministrationFailure.forbidden,
          ),
        );

      case AdministrationFailure.unavailable:
      case AdministrationFailure.unexpected:
        emit(
          AdminOverviewState(
            phase: previousOverview == null
                ? AdminOverviewPhase.failure
                : AdminOverviewPhase.refreshFailure,
            overview: previousOverview,
            failure: failure,
          ),
        );
    }
  }

  @override
  Future<void> close() async {
    ++_requestGeneration;

    final subscriptionCancellation = _authSubscription.cancel();

    await super.close();

    await subscriptionCancellation;
  }
}
