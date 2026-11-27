import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';

import '../domain/admin_user.dart';
import '../domain/admin_user_action_failure.dart';
import '../domain/admin_user_actions_repository.dart';
import '../domain/administration_failure.dart';

import 'admin_user_actions_state.dart';

/// Manages administrative mutations for one selected user account.
///
/// The account representation is only updated after a server-confirmed
/// response. Results from older authentication sessions are discarded.
///
/// This Cubit never stores passwords or mutation request payloads.
class AdminUserActionsCubit extends Cubit<AdminUserActionsState> {
  AdminUserActionsCubit({
    required AdminUser user,
    required AdminUserActionsRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _observedSessionGeneration = authCubit.sessionGeneration,
       super(
         authCubit.state.isAuthenticated &&
                 authCubit.state.user?.isAdmin == true
             ? AdminUserActionsState(
                 phase: AdminUserActionsPhase.ready,
                 user: user,
               )
             : const AdminUserActionsState(),
       ) {
    _authSubscription = _authCubit.stream.listen(_onAuthStateChanged);
  }

  final AdminUserActionsRepository _repository;
  final AuthCubit _authCubit;

  late final StreamSubscription<AuthState> _authSubscription;

  int _observedSessionGeneration;

  /// Invalidates results from previous operations.
  int _operationGeneration = 0;

  bool _operationInProgress = false;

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

  bool _isCurrent({
    required int operationGeneration,
    required int sessionGeneration,
    required String administratorId,
  }) {
    if (isClosed || operationGeneration != _operationGeneration) {
      return false;
    }

    if (_authCubit.sessionGeneration != sessionGeneration) {
      return false;
    }

    final currentState = _authCubit.state;
    final currentUser = currentState.user;

    return currentState.isAuthenticated &&
        currentUser != null &&
        currentUser.isAdmin &&
        currentUser.id == administratorId;
  }

  /// Removes administrative account data and invalidates pending responses.
  void clear() {
    if (isClosed) return;

    ++_operationGeneration;
    _operationInProgress = false;

    emit(const AdminUserActionsState());
  }

  /// Removes recoverable feedback without changing the selected account.
  ///
  /// Does not restart a pending operation or clear access-denied states.
  void clearFeedback() {
    if (isClosed) return;

    final currentState = state;

    if (currentState.phase != AdminUserActionsPhase.success &&
        currentState.phase != AdminUserActionsPhase.failure) {
      return;
    }

    emit(
      AdminUserActionsState(
        phase: AdminUserActionsPhase.ready,
        user: currentState.user,
      ),
    );
  }

  bool _canStartOperation() {
    if (!_hasValidAdministrationSession()) return false;

    return !_operationInProgress && state.canSubmit;
  }

  /// Executes an operation that returns an updated account.
  ///
  /// Returns true only for a server-confirmed result belonging to the
  /// original administrator session.
  Future<bool> _executeUserMutation({
    required AdminUserAction action,
    required Future<AdminUser> Function(String userId) operation,
  }) async {
    if (!_canStartOperation()) return false;

    final currentUser = state.user!;

    final administratorId = _authCubit.state.user!.id;
    final sessionGeneration = _authCubit.sessionGeneration;
    final operationGeneration = ++_operationGeneration;

    _operationInProgress = true;

    emit(
      AdminUserActionsState(
        phase: AdminUserActionsPhase.submitting,
        user: currentUser,
        action: action,
      ),
    );

    try {
      final updatedUser = await operation(currentUser.id);

      if (!_isCurrent(
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        administratorId: administratorId,
      )) {
        return false;
      }

      // Never replace the selected account with another account.
      if (updatedUser.id != currentUser.id) {
        emit(
          AdminUserActionsState(
            phase: AdminUserActionsPhase.failure,
            user: currentUser,
            action: action,
            administrationFailure: AdministrationFailure.unexpected,
          ),
        );

        return false;
      }

      emit(
        AdminUserActionsState(
          phase: AdminUserActionsPhase.success,
          user: updatedUser,
          action: action,
        ),
      );

      return true;
    } on AdminUserActionException catch (error) {
      return _handleActionFailure(
        action: action,
        user: currentUser,
        failure: error.failure,
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        administratorId: administratorId,
      );
    } on AdministrationException catch (error) {
      return _handleAdministrationFailure(
        action: action,
        user: currentUser,
        failure: error.failure,
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        administratorId: administratorId,
      );
    } catch (_) {
      return _handleAdministrationFailure(
        action: action,
        user: currentUser,
        failure: AdministrationFailure.unexpected,
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        administratorId: administratorId,
      );
    } finally {
      if (operationGeneration == _operationGeneration) {
        _operationInProgress = false;
      }
    }
  }

  bool _handleActionFailure({
    required AdminUserAction action,
    required AdminUser user,
    required AdminUserActionFailure failure,
    required int operationGeneration,
    required int sessionGeneration,
    required String administratorId,
  }) {
    if (!_isCurrent(
      operationGeneration: operationGeneration,
      sessionGeneration: sessionGeneration,
      administratorId: administratorId,
    )) {
      return false;
    }

    emit(
      AdminUserActionsState(
        phase: AdminUserActionsPhase.failure,
        user: user,
        action: action,
        actionFailure: failure,
      ),
    );

    return false;
  }

  bool _handleAdministrationFailure({
    required AdminUserAction action,
    required AdminUser user,
    required AdministrationFailure failure,
    required int operationGeneration,
    required int sessionGeneration,
    required String administratorId,
  }) {
    if (!_isCurrent(
      operationGeneration: operationGeneration,
      sessionGeneration: sessionGeneration,
      administratorId: administratorId,
    )) {
      return false;
    }

    switch (failure) {
      case AdministrationFailure.unauthorized:
        emit(
          AdminUserActionsState(
            phase: AdminUserActionsPhase.unauthorized,
            action: action,
            administrationFailure: failure,
          ),
        );

      case AdministrationFailure.forbidden:
        emit(
          AdminUserActionsState(
            phase: AdminUserActionsPhase.forbidden,
            action: action,
            administrationFailure: failure,
          ),
        );

      case AdministrationFailure.unavailable:
      case AdministrationFailure.unexpected:
        emit(
          AdminUserActionsState(
            phase: AdminUserActionsPhase.failure,
            user: user,
            action: action,
            administrationFailure: failure,
          ),
        );
    }

    return false;
  }

  /// Activates or deactivates the selected account.
  Future<bool> setUserActive(bool isActive) {
    return _executeUserMutation(
      action: AdminUserAction.changeActiveStatus,
      operation: (userId) =>
          _repository.setUserActive(userId: userId, isActive: isActive),
    );
  }

  /// Grants or removes administrator privileges.
  Future<bool> setUserAdmin(bool isAdmin) {
    return _executeUserMutation(
      action: AdminUserAction.changeAdminStatus,
      operation: (userId) =>
          _repository.setUserAdmin(userId: userId, isAdmin: isAdmin),
    );
  }

  /// Resets the selected account's password.
  ///
  /// The new password is never placed in Cubit state.
  Future<bool> resetPassword(String newPassword) {
    return _executeSecurityOperation(
      action: AdminUserAction.resetPassword,
      operation: (userId) => _repository.resetUserPassword(
        userId: userId,
        newPassword: newPassword,
      ),
    );
  }

  /// Revokes all authentication sessions for the selected account.
  Future<bool> revokeSessions() {
    return _executeSecurityOperation(
      action: AdminUserAction.revokeSessions,
      operation: (userId) async {
        final result = await _repository.revokeUserSessions(userId: userId);

        return result.revokedCount;
      },
    );
  }

  /// Executes an operation that does not return an updated account.
  ///
  /// Password reset returns no content. Session revocation returns a count.
  Future<bool> _executeSecurityOperation({
    required AdminUserAction action,
    required Future<Object?> Function(String userId) operation,
  }) async {
    if (!_canStartOperation()) return false;

    final currentUser = state.user!;

    final administratorId = _authCubit.state.user!.id;
    final sessionGeneration = _authCubit.sessionGeneration;
    final operationGeneration = ++_operationGeneration;

    _operationInProgress = true;

    emit(
      AdminUserActionsState(
        phase: AdminUserActionsPhase.submitting,
        user: currentUser,
        action: action,
      ),
    );

    try {
      final result = await operation(currentUser.id);

      if (!_isCurrent(
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        administratorId: administratorId,
      )) {
        return false;
      }

      emit(
        AdminUserActionsState(
          phase: AdminUserActionsPhase.success,
          user: currentUser,
          action: action,
          revokedCount: action == AdminUserAction.revokeSessions
              ? result as int
              : null,
        ),
      );

      return true;
    } on AdminUserActionException catch (error) {
      return _handleActionFailure(
        action: action,
        user: currentUser,
        failure: error.failure,
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        administratorId: administratorId,
      );
    } on AdministrationException catch (error) {
      return _handleAdministrationFailure(
        action: action,
        user: currentUser,
        failure: error.failure,
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        administratorId: administratorId,
      );
    } catch (_) {
      return _handleAdministrationFailure(
        action: action,
        user: currentUser,
        failure: AdministrationFailure.unexpected,
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        administratorId: administratorId,
      );
    } finally {
      if (operationGeneration == _operationGeneration) {
        _operationInProgress = false;
      }
    }
  }

  @override
  Future<void> close() async {
    ++_operationGeneration;

    final cancellation = _authSubscription.cancel();

    await super.close();
    await cancellation;
  }
}
