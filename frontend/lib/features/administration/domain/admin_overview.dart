/// Aggregate information about a BeenAround installation.
///
/// Administrative overview data does not expose personal travel records.
class AdminOverview {
  const AdminOverview({required this.usersCount});

  final int usersCount;

  factory AdminOverview.fromJson(Map<String, dynamic> json) {
    final usersCount = json['users_count'];

    if (usersCount is! int || usersCount < 0) {
      throw const FormatException('Invalid administrator overview response.');
    }

    return AdminOverview(usersCount: usersCount);
  }
}
