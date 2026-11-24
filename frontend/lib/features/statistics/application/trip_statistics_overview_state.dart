import '../domain/trip_statistics_overview.dart';

enum TripStatisticsOverviewPhase { initial, loading, ready, failure }

class TripStatisticsOverviewState {
  const TripStatisticsOverviewState({
    this.phase = TripStatisticsOverviewPhase.initial,
    this.overview,
    this.errorMessage,
  });

  final TripStatisticsOverviewPhase phase;

  final TripStatisticsOverview? overview;

  final String? errorMessage;

  bool get isLoading => phase == TripStatisticsOverviewPhase.loading;

  bool get hasData =>
      phase == TripStatisticsOverviewPhase.ready && overview != null;

  bool get hasError => phase == TripStatisticsOverviewPhase.failure;
}
