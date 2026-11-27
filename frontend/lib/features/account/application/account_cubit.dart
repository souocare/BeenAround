import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';
import '../domain/account.dart';
import '../domain/account_repository.dart';
import '../domain/account_update.dart';
import 'account_state.dart';

class AccountCubit extends Cubit<AccountState> {
  AccountCubit({
    required AccountRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _observedSessionGeneration = authCubit.sessionGeneration,
       super(const AccountState()) {
    _authSubscription = _authCubit.stream.listen(_onAuthStateChanged);
  }

  final AccountRepository _repository;
  final AuthCubit _authCubit;
  int _observedSessionGeneration;

  late final StreamSubscription<AuthState> _authSubscription;

  int _requestGeneration = 0;

  bool _operationInProgress = false;

  void _onAuthStateChanged(AuthState authState) {
    if (isClosed) return;

    final currentGeneration = _authCubit.sessionGeneration;

    if (currentGeneration != _observedSessionGeneration) {
      _observedSessionGeneration = currentGeneration;

      // A new authentication generation must not inherit
      // personal information from the previous session.
      clear();
      return;
    }

    if (!authState.isAuthenticated || authState.user == null) {
      clear();
      return;
    }

    final account = state.account;

    if (account != null && account.id != authState.user!.id) {
      clear();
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

  void clear() {
    if (isClosed) return;

    ++_requestGeneration;

    _operationInProgress = false;

    emit(const AccountState());
  }

  Future<void> loadAccount() async {
    if (isClosed || _operationInProgress) return;

    final authState = _authCubit.state;
    final user = authState.user;

    if (!authState.isAuthenticated || user == null) {
      clear();
      return;
    }

    final requestGeneration = ++_requestGeneration;
    final sessionGeneration = _authCubit.sessionGeneration;
    final userId = user.id;

    _operationInProgress = true;

    emit(AccountState(phase: AccountPhase.loading, account: state.account));

    try {
      final account = await _repository.getAccount();

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      // The account returned by the backend must belong to the
      // authenticated user who initiated the request.
      if (account.id != userId) {
        emit(
          const AccountState(
            phase: AccountPhase.failure,
            failure: AccountFailure.unexpected,
          ),
        );
        return;
      }

      emit(AccountState(phase: AccountPhase.ready, account: account));
    } on AccountException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        AccountState(
          phase: AccountPhase.failure,
          account: state.account,
          failure: error.failure,
          conflictField: error.field,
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
        AccountState(
          phase: AccountPhase.failure,
          account: state.account,
          failure: AccountFailure.unexpected,
        ),
      );
    } finally {
      if (requestGeneration == _requestGeneration) {
        _operationInProgress = false;
      }
    }
  }

  Future<void> updateAccount(AccountUpdate update) async {
    if (isClosed || _operationInProgress) return;

    final currentAccount = state.account;

    if (currentAccount == null) return;

    final authState = _authCubit.state;
    final user = authState.user;

    if (!authState.isAuthenticated ||
        user == null ||
        user.id != currentAccount.id) {
      clear();
      return;
    }

    final requestGeneration = ++_requestGeneration;
    final sessionGeneration = _authCubit.sessionGeneration;
    final userId = user.id;

    _operationInProgress = true;

    emit(AccountState(phase: AccountPhase.saving, account: currentAccount));

    try {
      final updatedAccount = await _repository.updateAccount(update);

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      if (updatedAccount.id != userId) {
        emit(
          AccountState(
            phase: AccountPhase.failure,
            account: currentAccount,
            failure: AccountFailure.unexpected,
          ),
        );
        return;
      }

      // Synchronize the authenticated identity only after a successful PATCH.
      //
      // The AuthCubit verifies both the user ID and the original session
      // generation before accepting the update.
      final identityUpdated = _authCubit.updateAuthenticatedIdentity(
        expectedSessionGeneration: sessionGeneration,
        userId: userId,
        username: updatedAccount.username,
        displayName: updatedAccount.displayName,
      );

      if (!identityUpdated) {
        // The response no longer belongs to the active session.
        // Do not expose account information from the previous session.
        clear();
        return;
      }

      emit(AccountState(phase: AccountPhase.ready, account: updatedAccount));
    } on AccountException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        AccountState(
          phase: AccountPhase.failure,
          account: currentAccount,
          failure: error.failure,
          conflictField: error.field,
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
        AccountState(
          phase: AccountPhase.failure,
          account: currentAccount,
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
