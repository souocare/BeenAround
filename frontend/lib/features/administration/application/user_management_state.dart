import '../domain/admin_users_page.dart';
import '../domain/administration_failure.dart';

enum UserManagementPhase {
  initial,
  loading,
  ready,
  failure,
  unauthorized,
  forbidden,
}

/// Immutable state of the administrative user listing.
class UserManagementState {
  const UserManagementState({
    this.phase = UserManagementPhase.initial,
    this.page,
    this.failure,
    this.search = '',
    this.isActiveFilter,
    this.isAdminFilter,
    this.limit = 25,
    this.offset = 0,
  });

  final UserManagementPhase phase;

  /// Server-confirmed results for the current authenticated administrator.
  ///
  /// Must remain null unless the state is ready.
  final AdminUsersPage? page;

  final AdministrationFailure? failure;

  final String search;

  /// null = all, true = active, false = inactive.
  final bool? isActiveFilter;

  /// null = all, true = administrators, false = regular users.
  final bool? isAdminFilter;

  final int limit;
  final int offset;

  bool get isLoading => phase == UserManagementPhase.loading;

  bool get isReady => phase == UserManagementPhase.ready && page != null;

  bool get isAccessDenied =>
      phase == UserManagementPhase.unauthorized ||
      phase == UserManagementPhase.forbidden;

  bool get hasNextPage => isReady && page!.hasNextPage;

  bool get hasPreviousPage => isReady && page!.hasPreviousPage;

  bool get hasFilters =>
      search.isNotEmpty || isActiveFilter != null || isAdminFilter != null;

  UserManagementState copyWith({
    UserManagementPhase? phase,
    AdminUsersPage? page,
    AdministrationFailure? failure,
    String? search,
    bool? isActiveFilter,
    bool? isAdminFilter,
    int? limit,
    int? offset,
  }) {
    return UserManagementState(
      phase: phase ?? this.phase,
      page: page,
      failure: failure,
      search: search ?? this.search,
      isActiveFilter: isActiveFilter,
      isAdminFilter: isAdminFilter,
      limit: limit ?? this.limit,
      offset: offset ?? this.offset,
    );
  }
}
