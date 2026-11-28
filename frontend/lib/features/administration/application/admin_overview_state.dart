import '../domain/admin_overview.dart';
import '../domain/administration_failure.dart';

enum AdminOverviewPhase {
  initial,
  loading,
  ready,
  refreshing,
  refreshFailure,
  failure,
  unauthorized,
  forbidden,
}

/// Represents the administrative overview for the current session.
///
/// Previously confirmed data may be retained during a refresh or a
/// recoverable refresh failure, but never after an authorization failure.
class AdminOverviewState {
  const AdminOverviewState({
    this.phase = AdminOverviewPhase.initial,
    this.overview,
    this.failure,
  });

  final AdminOverviewPhase phase;

  /// Last server-confirmed administrative overview for the current session.
  ///
  /// Available only during ready, refreshing, and refreshFailure phases.
  final AdminOverview? overview;

  final AdministrationFailure? failure;

  /// Whether the initial overview is being loaded.
  bool get isLoading => phase == AdminOverviewPhase.loading;

  /// Whether a previously loaded overview is being refreshed.
  bool get isRefreshing => phase == AdminOverviewPhase.refreshing;

  /// Whether the latest request completed successfully.
  bool get isReady => phase == AdminOverviewPhase.ready && overview != null;

  /// Whether a refresh failed while retaining previously confirmed data.
  bool get hasRefreshFailure => phase == AdminOverviewPhase.refreshFailure;

  /// Whether an administrative overview is available for presentation.
  bool get hasOverview =>
      overview != null &&
      (phase == AdminOverviewPhase.ready ||
          phase == AdminOverviewPhase.refreshing ||
          phase == AdminOverviewPhase.refreshFailure);

  /// Whether an overview request is currently in progress.
  bool get isBusy => isLoading || isRefreshing;

  /// Whether the backend has denied access to administrative information.
  bool get isAccessDenied =>
      phase == AdminOverviewPhase.unauthorized ||
      phase == AdminOverviewPhase.forbidden;
}
