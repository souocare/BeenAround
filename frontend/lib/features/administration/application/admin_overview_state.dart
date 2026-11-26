import '../domain/admin_overview.dart';
import '../domain/administration_failure.dart';

enum AdminOverviewPhase {
  initial,
  loading,
  ready,
  failure,
  unauthorized,
  forbidden,
}

class AdminOverviewState {
  const AdminOverviewState({
    this.phase = AdminOverviewPhase.initial,
    this.overview,
    this.failure,
  });

  final AdminOverviewPhase phase;

  /// Server-confirmed administrative overview.
  ///
  /// Must be null unless the state is ready.
  final AdminOverview? overview;

  final AdministrationFailure? failure;

  bool get isLoading => phase == AdminOverviewPhase.loading;

  bool get isReady => phase == AdminOverviewPhase.ready && overview != null;

  bool get isAccessDenied =>
      phase == AdminOverviewPhase.unauthorized ||
      phase == AdminOverviewPhase.forbidden;
}
