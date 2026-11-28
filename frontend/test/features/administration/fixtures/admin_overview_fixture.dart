import 'package:beenaround/features/administration/domain/admin_overview.dart';

/// Creates a fresh, complete administrator overview JSON response.
///
/// Based on the actual backend response contract.
Map<String, dynamic> adminOverviewJson({int registeredCount = 1}) {
  final hasUsers = registeredCount > 0;

  return {
    'generated_at': '2026-11-28T13:50:02.833288Z',
    'application': <String, dynamic>{
      'name': 'BeenAround',
      'version': '0.1.0',
      'environment': 'development',
      'started_at': '2026-11-28T13:44:40.928948Z',
      'uptime_seconds': 321,
    },
    'health': <String, dynamic>{
      'api': 'operational',
      'database': 'operational',
    },
    'database': <String, dynamic>{
      'engine': 'sqlite',
      'size_bytes': 51650560,
      'migrations': <String, dynamic>{
        'status': 'up_to_date',
        'current_revisions': ['b708dc362b9d'],
        'expected_revisions': ['b708dc362b9d'],
      },
    },
    'users': <String, dynamic>{
      'registered_count': registeredCount,
      'active_count': registeredCount,
      'inactive_count': 0,
      'admin_count': hasUsers ? 1 : 0,
      'active_admin_count': hasUsers ? 1 : 0,
    },
    'sessions': <String, dynamic>{'active_count': hasUsers ? 3 : 0},
    'travel_records': <String, dynamic>{
      'country_visits_count': hasUsers ? 8 : 0,
      'city_visits_count': hasUsers ? 2 : 0,
      'flights_count': hasUsers ? 2 : 0,
      'trips_count': hasUsers ? 1 : 0,
    },
  };
}

/// Creates a valid domain object independently of JSON parsing.
///
/// Application and navigation tests should not depend on the JSON parser.
AdminOverview createAdminOverview({int registeredCount = 1}) {
  final hasUsers = registeredCount > 0;

  return AdminOverview(
    generatedAt: DateTime.utc(2026, 11, 28, 13, 50, 2),
    application: AdminApplicationOverview(
      name: 'BeenAround',
      version: '0.1.0',
      environment: 'development',
      startedAt: DateTime.utc(2026, 11, 28, 13, 44, 40),
      uptimeSeconds: 321,
    ),
    health: const AdminHealthOverview(
      api: AdminApiHealth.operational,
      database: AdminDatabaseHealth.operational,
    ),
    database: AdminDatabaseOverview(
      engine: 'sqlite',
      sizeBytes: 51650560,
      migrations: AdminMigrationOverview(
        status: AdminMigrationStatus.upToDate,
        currentRevisions: const ['b708dc362b9d'],
        expectedRevisions: const ['b708dc362b9d'],
      ),
    ),
    users: AdminUsersOverview(
      registeredCount: registeredCount,
      activeCount: registeredCount,
      inactiveCount: 0,
      adminCount: hasUsers ? 1 : 0,
      activeAdminCount: hasUsers ? 1 : 0,
    ),
    sessions: AdminSessionsOverview(activeCount: hasUsers ? 3 : 0),
    travelRecords: AdminTravelRecordsOverview(
      countryVisitsCount: hasUsers ? 8 : 0,
      cityVisitsCount: hasUsers ? 2 : 0,
      flightsCount: hasUsers ? 2 : 0,
      tripsCount: hasUsers ? 1 : 0,
    ),
  );
}
