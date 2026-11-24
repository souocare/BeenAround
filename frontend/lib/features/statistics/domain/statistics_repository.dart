import 'package:beenaround/features/statistics/domain/aviation_rankings.dart';

import 'aviation_overview.dart';
import 'statistics_highlights.dart';
import 'statistics_overview.dart';
import 'statistics_timeline.dart';
import 'geography_rankings.dart';
import 'geography_milestones.dart';
import 'geography_personal_details.dart';
import 'aviation_flight_records.dart';
import 'aviation_flight_activity.dart';
import 'trip_statistics_overview.dart';
import 'trip_records.dart';
import 'trip_insights.dart';

abstract interface class StatisticsRepository {
  Future<StatisticsOverview> getOverview();

  Future<StatisticsTimeline> getTimeline();

  Future<StatisticsHighlights> getHighlights();

  Future<GeographyRankings> getGeographyRankings();

  Future<GeographyMilestones> getGeographyMilestones();

  Future<GeographyPersonalDetails> getGeographyPersonalDetails();

  Future<AviationOverview> getAviationOverview();

  Future<AviationRankings> getAviationRankings();

  Future<AviationFlightRecords> getAviationFlightRecords();

  Future<AviationFlightActivity> getAviationFlightActivity();

  Future<TripStatisticsOverview> getTripStatisticsOverview();

  Future<TripRecords> getTripRecords();

  Future<TripInsights> getTripInsights();
}
