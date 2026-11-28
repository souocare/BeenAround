import 'package:flutter/material.dart';

import '../../../domain/admin_overview.dart';
import 'overview_metric_card.dart';
import 'overview_metric_grid.dart';
import 'overview_section.dart';

/// Displays privacy-conscious, instance-wide travel record counts.
///
/// Counts include records belonging to enabled and disabled accounts.
/// Visits represent stored visit records rather than unique destinations.
///
/// Flight counts include both planned and flown flights.
class OverviewTravelRecordsSection extends StatelessWidget {
  const OverviewTravelRecordsSection({required this.travelRecords, super.key});

  final AdminTravelRecordsOverview? travelRecords;

  @override
  Widget build(BuildContext context) {
    return OverviewSection(
      title: 'Travel Records',
      description:
          'Stored travel records across all accounts, including disabled '
          'accounts. Visit counts represent records, not unique destinations.',
      child: OverviewMetricGrid(
        children: [
          OverviewMetricCard(
            icon: Icons.public,
            label: 'Country Visits',
            value: travelRecords?.countryVisitsCount,
            description: 'Recorded country visits.',
          ),
          OverviewMetricCard(
            icon: Icons.location_city_outlined,
            label: 'City Visits',
            value: travelRecords?.cityVisitsCount,
            description: 'Recorded city visits.',
          ),
          OverviewMetricCard(
            icon: Icons.flight_outlined,
            label: 'Flights',
            value: travelRecords?.flightsCount,
            description: 'Planned and flown flights.',
          ),
          OverviewMetricCard(
            icon: Icons.luggage_outlined,
            label: 'Trips',
            value: travelRecords?.tripsCount,
            description: 'Stored trips.',
          ),
        ],
      ),
    );
  }
}
