import '../domain/statistics_timeline.dart';

enum StatisticsTimelinePhase { initial, loading, ready, failure }

class StatisticsTimelineState {
  const StatisticsTimelineState({
    this.phase = StatisticsTimelinePhase.initial,
    this.timeline,
    this.errorMessage,
  });

  final StatisticsTimelinePhase phase;
  final StatisticsTimeline? timeline;
  final String? errorMessage;

  bool get isLoading => phase == StatisticsTimelinePhase.loading;

  bool get hasData =>
      phase == StatisticsTimelinePhase.ready && timeline != null;

  bool get hasError => phase == StatisticsTimelinePhase.failure;
}
