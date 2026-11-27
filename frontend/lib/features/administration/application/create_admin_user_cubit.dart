import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';

import '../domain/admin_user_create_request.dart';
import '../domain/admin_user_creation_failure.dart';
import '../domain/administration_failure.dart';
import '../domain/user_management_repository.dart';

import 'create_admin_user_state.dart';

/// Creates user accounts through the administrative API.
///
/// Operations are scoped to the current authenticated administrator.
/// Results from previous authentication sessions are discarded.
///
/// This Cubit never stores passwords or request payloads in its state.
class CreateAdminUserCubit extends Cubit<CreateAdminUserState> {
  CreateAdminUserCubit({
    required UserManagementRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _observedSessionGeneration = authCubit.sessionGeneration,
       super(const CreateAdminUserState()) {
    _authSubscription = _authCubit.stream.listen(_onAuthStateChanged);
  }

  final UserManagementRepository _repository;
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
    required String userId,
  }) {
    if (isClosed || operationGeneration != _operationGeneration) {
      return false;
    }

    if (_authCubit.sessionGeneration != sessionGeneration) {
      return false;
    }

    final authState = _authCubit.state;
    final currentUser = authState.user;

    return authState.isAuthenticated &&
        currentUser != null &&
        currentUser.isAdmin &&
        currentUser.id == userId;
  }

  /// Clears the result and invalidates pending responses.
  ///
  /// This cannot cancel a request already sent to the server.
  void clear() {
    if (isClosed) return;

    ++_operationGeneration;
    _operationInProgress = false;

    emit(const CreateAdminUserState());
  }

  /// Creates a new user account.
  ///
  /// Returns true only if the server confirmed creation and the
  /// original administrator session is still current.
  ///
  /// A false result does not necessarily mean the server rejected
  /// the mutation: the authentication session may have changed
  /// while the request was in flight.
  Future<bool> createUser(AdminUserCreateRequest request) async {
    if (!_hasValidAdministrationSession()) return false;

    if (!state.canSubmit || _operationInProgress) {
      return false;
    }

    final userId = _authCubit.state.user!.id;
    final sessionGeneration = _authCubit.sessionGeneration;
    final operationGeneration = ++_operationGeneration;

    _operationInProgress = true;

    emit(const CreateAdminUserState(phase: CreateAdminUserPhase.submitting));

    try {
      final createdUser = await _repository.createUser(request);

      if (!_isCurrent(
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return false;
      }

      emit(
        CreateAdminUserState(
          phase: CreateAdminUserPhase.success,
          createdUser: createdUser,
        ),
      );

      return true;
    } on AdminUserCreationException catch (error) {
      if (!_isCurrent(
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return false;
      }

      switch (error.failure) {
        case AdminUserCreationFailure.conflict:
          emit(
            CreateAdminUserState(
              phase: CreateAdminUserPhase.conflict,
              creationFailure: error.failure,
            ),
          );

        case AdminUserCreationFailure.validation:
          emit(
            CreateAdminUserState(
              phase: CreateAdminUserPhase.validation,
              creationFailure: error.failure,
            ),
          );
      }

      return false;
    } on AdministrationException catch (error) {
      if (!_isCurrent(
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return false;
      }

      switch (error.failure) {
        case AdministrationFailure.unauthorized:
          emit(
            CreateAdminUserState(
              phase: CreateAdminUserPhase.unauthorized,
              administrationFailure: error.failure,
            ),
          );

        case AdministrationFailure.forbidden:
          emit(
            CreateAdminUserState(
              phase: CreateAdminUserPhase.forbidden,
              administrationFailure: error.failure,
            ),
          );

        case AdministrationFailure.unavailable:
        case AdministrationFailure.unexpected:
          emit(
            CreateAdminUserState(
              phase: CreateAdminUserPhase.failure,
              administrationFailure: error.failure,
            ),
          );
      }

      return false;
    } catch (_) {
      if (!_isCurrent(
        operationGeneration: operationGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return false;
      }

      emit(
        const CreateAdminUserState(
          phase: CreateAdminUserPhase.failure,
          administrationFailure: AdministrationFailure.unexpected,
        ),
      );

      return false;
    } finally {
      if (operationGeneration == _operationGeneration) {
        _operationInProgress = false;
      }
    }
  }

  @override
  Future<void> close() async {
    ++_operationGeneration;

    final subscriptionCancellation = _authSubscription.cancel();

    await super.close();
    await subscriptionCancellation;
  }

  /// Clears recoverable submission errors when the administrator edits
  /// the form, without changing an active or completed submission.
  void clearRecoverableError() {
    if (isClosed) return;

    switch (state.phase) {
      case CreateAdminUserPhase.conflict:
      case CreateAdminUserPhase.validation:
      case CreateAdminUserPhase.failure:
        emit(const CreateAdminUserState());

      case CreateAdminUserPhase.initial:
      case CreateAdminUserPhase.submitting:
      case CreateAdminUserPhase.success:
      case CreateAdminUserPhase.unauthorized:
      case CreateAdminUserPhase.forbidden:
        return;
    }
  }
}
