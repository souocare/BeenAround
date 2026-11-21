import 'statistics_overview.dart';

abstract interface class StatisticsRepository {
  Future<StatisticsOverview> getOverview();
}
