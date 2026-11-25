import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';
import '../domain/account_repository.dart';
import 'change_password_state.dart';

class ChangePasswordCubit extends Cubit<ChangePasswordState> {
  ChangePasswordCubit({
    required AccountRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _observedSessionGeneration = authCubit.sessionGeneration,
       super(const ChangePasswordState()) {
    _authSubscription = _authCubit.stream.listen(_onAuthStateChanged);
  }

  final AccountRepository _repository;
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
      reset();
      return;
    }

    if (!authState.isAuthenticated || authState.user == null) {
      reset();
    }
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

  void reset() {
    if (isClosed) return;

    ++_requestGeneration;
    _operationInProgress = false;

    emit(const ChangePasswordState());
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (isClosed || _operationInProgress) return;

    final authState = _authCubit.state;
    final user = authState.user;

    if (!authState.isAuthenticated || user == null) {
      reset();
      return;
    }

    final requestGeneration = ++_requestGeneration;
    final sessionGeneration = _authCubit.sessionGeneration;
    final userId = user.id;

    _operationInProgress = true;

    emit(const ChangePasswordState(phase: ChangePasswordPhase.submitting));

    try {
      await _repository.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(const ChangePasswordState(phase: ChangePasswordPhase.success));
    } on AccountException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        ChangePasswordState(
          phase: ChangePasswordPhase.failure,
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
        const ChangePasswordState(
          phase: ChangePasswordPhase.failure,
          failure: AccountFailure.unexpected,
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

    await _authSubscription.cancel();

    await super.close();
  }
}
