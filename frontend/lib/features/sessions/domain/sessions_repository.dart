import 'auth_session.dart';

abstract interface class SessionsRepository {
  /// Retrieves active sessions belonging to the authenticated user.
  ///
  /// The backend determines which session is current.
  Future<List<AuthSession>> getSessions();

  /// Revokes one other active session.
  ///
  /// The current session cannot be revoked through this operation.
  Future<void> revokeSession(String sessionId);

  /// Revokes every other session while preserving the current session.
  Future<void> revokeAllOtherSessions();
}
