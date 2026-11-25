import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';
import '../domain/auth_session.dart';
import '../domain/sessions_failure.dart';
import '../domain/sessions_repository.dart';
import 'sessions_state.dart';

class SessionsCubit extends Cubit<SessionsState> {
  SessionsCubit({
    required SessionsRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _observedSessionGeneration = authCubit.sessionGeneration,
       super(SessionsState()) {
    _authSubscription = _authCubit.stream.listen(_onAuthStateChanged);
  }

  final SessionsRepository _repository;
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

      // Authentication generations must never share session data.
      clear();
      return;
    }

    if (!authState.isAuthenticated || authState.user == null) {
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

  void clear() {
    if (isClosed) return;

    ++_requestGeneration;

    _operationInProgress = false;

    emit(SessionsState());
  }

  Future<void> loadSessions() async {
    if (!_hasValidAuthentication() || _operationInProgress) {
      return;
    }

    final user = _authCubit.state.user!;

    final requestGeneration = ++_requestGeneration;
    final sessionGeneration = _authCubit.sessionGeneration;
    final userId = user.id;

    _operationInProgress = true;

    emit(SessionsState(phase: SessionsPhase.loading, sessions: state.sessions));

    try {
      final sessions = await _repository.getSessions();

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(SessionsState(phase: SessionsPhase.ready, sessions: sessions));
    } on SessionsException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        SessionsState(
          phase: SessionsPhase.failure,
          sessions: state.sessions,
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
        SessionsState(
          phase: SessionsPhase.failure,
          sessions: state.sessions,
          failure: SessionsFailure.unexpected,
        ),
      );
    } finally {
      if (requestGeneration == _requestGeneration) {
        _operationInProgress = false;
      }
    }
  }

  Future<void> revokeSession(String sessionId) async {
    if (!_hasValidAuthentication() ||
        _operationInProgress ||
        state.phase != SessionsPhase.ready) {
      return;
    }

    AuthSession? target;

    for (final session in state.sessions) {
      if (session.id == sessionId) {
        target = session;
        break;
      }
    }

    if (target == null) {
      emit(
        SessionsState(
          phase: SessionsPhase.ready,
          sessions: state.sessions,
          actionFailure: SessionsFailure.notFound,
        ),
      );
      return;
    }

    if (target.isCurrent) {
      emit(
        SessionsState(
          phase: SessionsPhase.ready,
          sessions: state.sessions,
          actionFailure: SessionsFailure.currentSession,
        ),
      );
      return;
    }

    final userId = _authCubit.state.user!.id;

    final requestGeneration = ++_requestGeneration;
    final sessionGeneration = _authCubit.sessionGeneration;

    _operationInProgress = true;

    emit(
      SessionsState(
        phase: SessionsPhase.ready,
        sessions: state.sessions,
        revokingSessionId: sessionId,
      ),
    );

    try {
      await _repository.revokeSession(sessionId);

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      final remainingSessions = state.sessions
          .where((session) => session.id != sessionId)
          .toList(growable: false);

      emit(
        SessionsState(
          phase: SessionsPhase.ready,
          sessions: remainingSessions,
          actionSuccess: SessionActionSuccess.revokedSession,
        ),
      );
    } on SessionsException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        SessionsState(
          phase: SessionsPhase.ready,
          sessions: state.sessions,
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
        SessionsState(
          phase: SessionsPhase.ready,
          sessions: state.sessions,
          actionFailure: SessionsFailure.unexpected,
        ),
      );
    } finally {
      if (requestGeneration == _requestGeneration) {
        _operationInProgress = false;
      }
    }
  }

  Future<void> revokeAllOtherSessions() async {
    if (!_hasValidAuthentication() ||
        _operationInProgress ||
        state.phase != SessionsPhase.ready) {
      return;
    }

    if (state.otherSessionsCount == 0) {
      return;
    }

    final userId = _authCubit.state.user!.id;

    final requestGeneration = ++_requestGeneration;
    final sessionGeneration = _authCubit.sessionGeneration;

    _operationInProgress = true;

    emit(
      SessionsState(
        phase: SessionsPhase.ready,
        sessions: state.sessions,
        revokingOthers: true,
      ),
    );

    try {
      await _repository.revokeAllOtherSessions();

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      final currentSessions = state.sessions
          .where((session) => session.isCurrent)
          .toList(growable: false);

      emit(
        SessionsState(
          phase: SessionsPhase.ready,
          sessions: currentSessions,
          actionSuccess: SessionActionSuccess.revokedOthers,
        ),
      );
    } on SessionsException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        SessionsState(
          phase: SessionsPhase.ready,
          sessions: state.sessions,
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
        SessionsState(
          phase: SessionsPhase.ready,
          sessions: state.sessions,
          actionFailure: SessionsFailure.unexpected,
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
