/// Server-confirmed result of an administrative session revocation.
class AdminSessionRevocation {
  const AdminSessionRevocation({required this.revokedCount});

  final int revokedCount;

  factory AdminSessionRevocation.fromJson(Map<String, dynamic> json) {
    final revokedCount = json['revoked_count'];

    if (revokedCount is! int || revokedCount < 0) {
      throw const FormatException(
        'Invalid administrative session revocation response.',
      );
    }

    return AdminSessionRevocation(revokedCount: revokedCount);
  }
}
