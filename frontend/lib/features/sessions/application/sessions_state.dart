import '../domain/auth_session.dart';
import '../domain/sessions_failure.dart';

enum SessionsPhase { initial, loading, ready, failure }

class SessionsState {
  SessionsState({
    this.phase = SessionsPhase.initial,
    List<AuthSession> sessions = const [],
    this.failure,
    this.revokingSessionId,
    this.revokingOthers = false,
    this.actionFailure,
  }) : sessions = List<AuthSession>.unmodifiable(sessions);

  final SessionsPhase phase;
  final List<AuthSession> sessions;

  /// Failure while loading the session list.
  final SessionsFailure? failure;

  /// Session currently being revoked.
  final String? revokingSessionId;

  /// Whether all other sessions are being revoked.
  final bool revokingOthers;

  /// Failure from a session revocation operation.
  final SessionsFailure? actionFailure;

  bool get isLoading => phase == SessionsPhase.loading;

  bool get isReady => phase == SessionsPhase.ready;

  bool get hasError => phase == SessionsPhase.failure;

  bool get isRevoking => revokingSessionId != null || revokingOthers;

  bool get hasSessions => sessions.isNotEmpty;

  int get otherSessionsCount =>
      sessions.where((session) => !session.isCurrent).length;
}
