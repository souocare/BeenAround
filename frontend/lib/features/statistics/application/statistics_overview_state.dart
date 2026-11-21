import '../domain/statistics_overview.dart';

enum StatisticsOverviewPhase { initial, loading, ready, failure }

class StatisticsOverviewState {
  const StatisticsOverviewState({
    this.phase = StatisticsOverviewPhase.initial,
    this.overview,
    this.errorMessage,
  });

  final StatisticsOverviewPhase phase;
  final StatisticsOverview? overview;
  final String? errorMessage;

  bool get isLoading => phase == StatisticsOverviewPhase.loading;

  bool get hasData =>
      phase == StatisticsOverviewPhase.ready && overview != null;

  bool get hasError => phase == StatisticsOverviewPhase.failure;
}
