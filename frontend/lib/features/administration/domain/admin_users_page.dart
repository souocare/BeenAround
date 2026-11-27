import 'admin_user.dart';

/// Server-confirmed page of administrator-visible user accounts.
class AdminUsersPage {
  const AdminUsersPage({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  final List<AdminUser> items;

  /// Number of accounts matching the current server-side filters.
  final int total;

  final int limit;
  final int offset;

  bool get hasPreviousPage => offset > 0;

  bool get hasNextPage => offset + items.length < total;

  factory AdminUsersPage.fromJson(Map<String, dynamic> json) {
    final items = json['items'];
    final total = json['total'];
    final limit = json['limit'];
    final offset = json['offset'];

    if (items is! List ||
        total is! int ||
        total < 0 ||
        limit is! int ||
        limit < 1 ||
        limit > 100 ||
        offset is! int ||
        offset < 0) {
      throw const FormatException('Invalid administrator users page.');
    }

    if (items.length > limit) {
      throw const FormatException(
        'Administrator users page exceeds its limit.',
      );
    }

    final parsedItems = <AdminUser>[];

    for (final item in items) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid administrator users page item.');
      }

      parsedItems.add(AdminUser.fromJson(item));
    }

    return AdminUsersPage(
      items: List.unmodifiable(parsedItems),
      total: total,
      limit: limit,
      offset: offset,
    );
  }
}
