import 'statistics_highlights.dart';
import 'statistics_overview.dart';
import 'statistics_timeline.dart';

abstract interface class StatisticsRepository {
  Future<StatisticsOverview> getOverview();

  Future<StatisticsTimeline> getTimeline();

  Future<StatisticsHighlights> getHighlights();
}
