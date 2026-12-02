import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';
import '../domain/account_repository.dart';
import 'delete_account_state.dart';

class DeleteAccountCubit extends Cubit<DeleteAccountState> {
  DeleteAccountCubit({
    required AccountRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _sessionGeneration = authCubit.sessionGeneration,
       _userId = authCubit.state.user?.id,
       super(const DeleteAccountState()) {
    _authSubscription = _authCubit.stream.listen(
      _onAuthStateChanged,
      onDone: _invalidate,
    );

    if (!hasValidSession) {
      _invalidate();
    }
  }

  final AccountRepository _repository;
  final AuthCubit _authCubit;

  final int _sessionGeneration;
  final String? _userId;

  late final StreamSubscription<AuthState> _authSubscription;

  bool _closing = false;
  bool _operationInProgress = false;

  bool get hasValidSession {
    return !_closing &&
        !isClosed &&
        !_authCubit.isClosed &&
        _userId != null &&
        _authCubit.sessionGeneration == _sessionGeneration &&
        _authCubit.state.isAuthenticated &&
        _authCubit.state.user?.id == _userId;
  }

  void _onAuthStateChanged(AuthState _) {
    if (!hasValidSession) {
      _invalidate();
    }
  }

  void _invalidate() {
    if (_closing || isClosed || state.isInvalidated) {
      return;
    }

    emit(const DeleteAccountState(phase: DeleteAccountPhase.invalidated));
  }

  Future<void> deleteAccount({required String currentPassword}) async {
    if (_operationInProgress || !state.canSubmit) {
      return;
    }

    if (!hasValidSession) {
      _invalidate();
      return;
    }

    if (currentPassword.isEmpty || currentPassword.runes.length > 1024) {
      emit(
        const DeleteAccountState(
          phase: DeleteAccountPhase.failure,
          failure: AccountDeletionFailure.validation,
        ),
      );
      return;
    }

    _operationInProgress = true;

    emit(const DeleteAccountState(phase: DeleteAccountPhase.submitting));

    try {
      await _repository.deleteAccount(currentPassword: currentPassword);

      // A successful deletion must invalidate the original session,
      // even if the page was disposed while the request was pending.
      //
      // The generation check prevents an old response from affecting
      // a subsequent login.
      await _authCubit.invalidateSession(
        expectedGeneration: _sessionGeneration,
      );

      _invalidate();
    } on AccountDeletionException catch (error) {
      await _handleFailure(error.failure);
    } catch (_) {
      await _handleFailure(AccountDeletionFailure.uncertainOutcome);
    } finally {
      _operationInProgress = false;
    }
  }

  Future<void> _handleFailure(AccountDeletionFailure failure) async {
    if (failure == AccountDeletionFailure.uncertainOutcome &&
        !_authCubit.isClosed &&
        _authCubit.sessionGeneration == _sessionGeneration) {
      // The deletion may have committed before the response was lost.
      // Revalidate the original session before presenting a failure.
      await _authCubit.revalidateAuthenticatedIdentity(
        expectedSessionGeneration: _sessionGeneration,
      );
    }

    if (!hasValidSession) {
      _invalidate();
      return;
    }

    emit(
      DeleteAccountState(phase: DeleteAccountPhase.failure, failure: failure),
    );
  }

  @override
  Future<void> close() async {
    _closing = true;

    await _authSubscription.cancel();

    await super.close();
  }
}
