enum SessionsFailure {
  unauthorized,
  notFound,
  currentSession,
  unavailable,
  unexpected,
}

class SessionsException implements Exception {
  const SessionsException(this.failure);

  final SessionsFailure failure;
}
