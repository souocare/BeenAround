import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/admin_overview_fixture.dart';

void main() {
  group('AdminOverview', () {
    test('parses the complete backend response', () {
      final overview = AdminOverview.fromJson(adminOverviewJson());

      expect(
        overview.generatedAt,
        DateTime.parse('2026-11-28T13:50:02.833288Z'),
      );

      expect(overview.generatedAt.isUtc, isTrue);

      expect(overview.application.name, 'BeenAround');
      expect(overview.application.version, '0.1.0');
      expect(overview.application.environment, 'development');

      expect(
        overview.application.startedAt,
        DateTime.parse('2026-11-28T13:44:40.928948Z'),
      );

      expect(overview.application.uptimeSeconds, 321);

      expect(overview.health.api, AdminApiHealth.operational);
      expect(overview.health.database, AdminDatabaseHealth.operational);

      expect(overview.database.engine, 'sqlite');
      expect(overview.database.sizeBytes, 51650560);

      expect(
        overview.database.migrations.status,
        AdminMigrationStatus.upToDate,
      );

      expect(overview.database.migrations.currentRevisions, ['b708dc362b9d']);

      expect(overview.database.migrations.expectedRevisions, ['b708dc362b9d']);

      expect(overview.users?.registeredCount, 1);
      expect(overview.users?.activeCount, 1);
      expect(overview.users?.inactiveCount, 0);
      expect(overview.users?.adminCount, 1);
      expect(overview.users?.activeAdminCount, 1);

      expect(overview.sessions?.activeCount, 3);

      expect(overview.travelRecords?.countryVisitsCount, 8);
      expect(overview.travelRecords?.cityVisitsCount, 2);
      expect(overview.travelRecords?.flightsCount, 2);
      expect(overview.travelRecords?.tripsCount, 1);
    });

    test('preserves distinct aggregate counts', () {
      final json = adminOverviewJson();

      json['users'] = <String, dynamic>{
        'registered_count': 12,
        'active_count': 9,
        'inactive_count': 3,
        'admin_count': 4,
        'active_admin_count': 2,
      };

      json['sessions'] = <String, dynamic>{'active_count': 17};

      json['travel_records'] = <String, dynamic>{
        'country_visits_count': 325,
        'city_visits_count': 892,
        'flights_count': 217,
        'trips_count': 48,
      };

      final overview = AdminOverview.fromJson(json);

      expect(overview.users?.registeredCount, 12);
      expect(overview.users?.activeCount, 9);
      expect(overview.users?.inactiveCount, 3);
      expect(overview.users?.adminCount, 4);
      expect(overview.users?.activeAdminCount, 2);

      expect(overview.sessions?.activeCount, 17);

      expect(overview.travelRecords?.countryVisitsCount, 325);
      expect(overview.travelRecords?.cityVisitsCount, 892);
      expect(overview.travelRecords?.flightsCount, 217);
      expect(overview.travelRecords?.tripsCount, 48);
    });

    test('preserves zero aggregate counts', () {
      final overview = AdminOverview.fromJson(
        adminOverviewJson(registeredCount: 0),
      );

      expect(overview.users?.registeredCount, 0);
      expect(overview.users?.activeCount, 0);
      expect(overview.users?.inactiveCount, 0);
      expect(overview.users?.adminCount, 0);
      expect(overview.users?.activeAdminCount, 0);

      expect(overview.sessions?.activeCount, 0);

      expect(overview.travelRecords?.countryVisitsCount, 0);
      expect(overview.travelRecords?.cityVisitsCount, 0);
      expect(overview.travelRecords?.flightsCount, 0);
      expect(overview.travelRecords?.tripsCount, 0);
    });

    test('preserves unavailable aggregate sections', () {
      final json = adminOverviewJson();

      _section(json, 'health')['database'] = 'unavailable';

      json['users'] = null;
      json['sessions'] = null;
      json['travel_records'] = null;

      final overview = AdminOverview.fromJson(json);

      expect(overview.health.database, AdminDatabaseHealth.unavailable);

      expect(overview.users, isNull);
      expect(overview.sessions, isNull);
      expect(overview.travelRecords, isNull);
    });

    test('preserves unavailable runtime and storage information', () {
      final json = adminOverviewJson();

      final application = _section(json, 'application');
      application['started_at'] = null;
      application['uptime_seconds'] = null;

      _section(json, 'database')['size_bytes'] = null;

      final overview = AdminOverview.fromJson(json);

      expect(overview.application.startedAt, isNull);
      expect(overview.application.uptimeSeconds, isNull);
      expect(overview.database.sizeBytes, isNull);
    });

    test('preserves zero uptime and database size', () {
      final json = adminOverviewJson();

      _section(json, 'application')['uptime_seconds'] = 0;
      _section(json, 'database')['size_bytes'] = 0;

      final overview = AdminOverview.fromJson(json);

      expect(overview.application.uptimeSeconds, 0);
      expect(overview.database.sizeBytes, 0);
    });

    test('normalizes timezone offsets to UTC', () {
      final json = adminOverviewJson();

      json['generated_at'] = '2026-11-28T14:50:02+01:00';

      _section(json, 'application')['started_at'] = '2026-11-28T14:44:40+01:00';

      final overview = AdminOverview.fromJson(json);

      expect(overview.generatedAt, DateTime.utc(2026, 11, 28, 13, 50, 2));

      expect(
        overview.application.startedAt,
        DateTime.utc(2026, 11, 28, 13, 44, 40),
      );

      expect(overview.generatedAt.isUtc, isTrue);
      expect(overview.application.startedAt?.isUtc, isTrue);
    });

    const migrationStatuses = {
      'up_to_date': AdminMigrationStatus.upToDate,
      'behind': AdminMigrationStatus.behind,
      'unversioned': AdminMigrationStatus.unversioned,
      'mismatch': AdminMigrationStatus.mismatch,
      'unknown': AdminMigrationStatus.unknown,
    };

    for (final entry in migrationStatuses.entries) {
      test('parses migration status ${entry.key}', () {
        final json = adminOverviewJson();

        _migrations(json)['status'] = entry.key;

        final overview = AdminOverview.fromJson(json);

        expect(overview.database.migrations.status, entry.value);
      });
    }

    test('preserves multiple migration revisions', () {
      final json = adminOverviewJson();

      final migrations = _migrations(json);

      migrations['current_revisions'] = ['revision-a', 'revision-b'];
      migrations['expected_revisions'] = ['revision-c', 'revision-d'];

      final overview = AdminOverview.fromJson(json);

      expect(overview.database.migrations.currentRevisions, [
        'revision-a',
        'revision-b',
      ]);

      expect(overview.database.migrations.expectedRevisions, [
        'revision-c',
        'revision-d',
      ]);
    });

    test('distinguishes empty and unavailable revision lists', () {
      final json = adminOverviewJson();

      final migrations = _migrations(json);

      migrations['status'] = 'unknown';
      migrations['current_revisions'] = <String>[];
      migrations['expected_revisions'] = null;

      final overview = AdminOverview.fromJson(json);

      expect(overview.database.migrations.currentRevisions, isEmpty);

      expect(overview.database.migrations.expectedRevisions, isNull);
    });

    test('parsed migration revisions are immutable', () {
      final overview = AdminOverview.fromJson(adminOverviewJson());

      expect(
        () => overview.database.migrations.currentRevisions!.add('new'),
        throwsUnsupportedError,
      );

      expect(
        () => overview.database.migrations.expectedRevisions!.clear(),
        throwsUnsupportedError,
      );
    });

    test('migration constructor copies caller-owned lists', () {
      final current = ['revision-a'];
      final expected = ['revision-b'];

      final migrations = AdminMigrationOverview(
        status: AdminMigrationStatus.behind,
        currentRevisions: current,
        expectedRevisions: expected,
      );

      current.add('revision-c');
      expected.clear();

      expect(migrations.currentRevisions, ['revision-a']);
      expect(migrations.expectedRevisions, ['revision-b']);
    });

    test('accepts additional fields for forward compatibility', () {
      final json = adminOverviewJson();

      json['future_field'] = true;

      _section(json, 'application')['future_field'] = 'value';

      final overview = AdminOverview.fromJson(json);

      expect(overview.application.name, 'BeenAround');
    });

    test('rejects the legacy overview contract', () {
      expect(
        () => AdminOverview.fromJson({'users_count': 5}),
        throwsFormatException,
      );
    });

    const rootFields = [
      'generated_at',
      'application',
      'health',
      'database',
      'users',
      'sessions',
      'travel_records',
    ];

    for (final field in rootFields) {
      test('rejects missing root field $field', () {
        final json = adminOverviewJson()..remove(field);

        expect(() => AdminOverview.fromJson(json), throwsFormatException);
      });
    }

    const objectFields = [
      'application',
      'health',
      'database',
      'users',
      'sessions',
      'travel_records',
    ];

    for (final field in objectFields) {
      test('rejects invalid object field $field', () {
        final json = adminOverviewJson();

        json[field] = 'invalid';

        expect(() => AdminOverview.fromJson(json), throwsFormatException);
      });
    }

    const requiredObjects = ['application', 'health', 'database'];

    for (final field in requiredObjects) {
      test('rejects null required object $field', () {
        final json = adminOverviewJson();

        json[field] = null;

        expect(() => AdminOverview.fromJson(json), throwsFormatException);
      });
    }

    const sectionFields = <String, List<String>>{
      'application': [
        'name',
        'version',
        'environment',
        'started_at',
        'uptime_seconds',
      ],
      'health': ['api', 'database'],
      'database': ['engine', 'size_bytes', 'migrations'],
      'users': [
        'registered_count',
        'active_count',
        'inactive_count',
        'admin_count',
        'active_admin_count',
      ],
      'sessions': ['active_count'],
      'travel_records': [
        'country_visits_count',
        'city_visits_count',
        'flights_count',
        'trips_count',
      ],
    };

    for (final entry in sectionFields.entries) {
      for (final field in entry.value) {
        test('rejects missing ${entry.key}.$field', () {
          final json = adminOverviewJson();

          _section(json, entry.key).remove(field);

          expect(() => AdminOverview.fromJson(json), throwsFormatException);
        });
      }
    }

    const migrationFields = [
      'status',
      'current_revisions',
      'expected_revisions',
    ];

    for (final field in migrationFields) {
      test('rejects missing migration field $field', () {
        final json = adminOverviewJson();

        _migrations(json).remove(field);

        expect(() => AdminOverview.fromJson(json), throwsFormatException);
      });
    }

    const countFields = <String, List<String>>{
      'application': ['uptime_seconds'],
      'database': ['size_bytes'],
      'users': [
        'registered_count',
        'active_count',
        'inactive_count',
        'admin_count',
        'active_admin_count',
      ],
      'sessions': ['active_count'],
      'travel_records': [
        'country_visits_count',
        'city_visits_count',
        'flights_count',
        'trips_count',
      ],
    };

    const invalidCounts = <Object>[-1, 1.5, '5', true];

    for (final entry in countFields.entries) {
      for (final field in entry.value) {
        for (final invalid in invalidCounts) {
          test('rejects invalid ${entry.key}.$field: $invalid', () {
            final json = adminOverviewJson();

            _section(json, entry.key)[field] = invalid;

            expect(() => AdminOverview.fromJson(json), throwsFormatException);
          });
        }
      }
    }

    test('rejects null required aggregate count', () {
      final json = adminOverviewJson();

      _section(json, 'users')['registered_count'] = null;

      expect(() => AdminOverview.fromJson(json), throwsFormatException);
    });

    const invalidTimestamps = <Object?>[
      null,
      123,
      'invalid-date',
      '2026-11-28T13:50:02',
      '2026-11-28',
    ];

    for (final value in invalidTimestamps) {
      test('rejects invalid generated timestamp: $value', () {
        final json = adminOverviewJson();

        json['generated_at'] = value;

        expect(() => AdminOverview.fromJson(json), throwsFormatException);
      });
    }

    test('rejects startup timestamp without timezone', () {
      final json = adminOverviewJson();

      _section(json, 'application')['started_at'] = '2026-11-28T13:44:40';

      expect(() => AdminOverview.fromJson(json), throwsFormatException);
    });

    test('rejects unsupported API health status', () {
      final json = adminOverviewJson();

      _section(json, 'health')['api'] = 'unsupported';

      expect(() => AdminOverview.fromJson(json), throwsFormatException);
    });

    test('rejects unsupported database health status', () {
      final json = adminOverviewJson();

      _section(json, 'health')['database'] = 'unsupported';

      expect(() => AdminOverview.fromJson(json), throwsFormatException);
    });

    test('rejects unsupported migration status', () {
      final json = adminOverviewJson();

      _migrations(json)['status'] = 'unsupported';

      expect(() => AdminOverview.fromJson(json), throwsFormatException);
    });

    test('rejects invalid migration object', () {
      final json = adminOverviewJson();

      _section(json, 'database')['migrations'] = null;

      expect(() => AdminOverview.fromJson(json), throwsFormatException);
    });

    const invalidRevisionLists = <Object>[
      'revision-a',
      123,
      [123],
      ['revision-a', null],
      ['revision-a', true],
    ];

    for (final field in ['current_revisions', 'expected_revisions']) {
      for (final value in invalidRevisionLists) {
        test('rejects invalid $field: $value', () {
          final json = adminOverviewJson();

          _migrations(json)[field] = value;

          expect(() => AdminOverview.fromJson(json), throwsFormatException);
        });
      }
    }

    test('rejects invalid application identity field', () {
      final json = adminOverviewJson();

      _section(json, 'application')['name'] = 123;

      expect(() => AdminOverview.fromJson(json), throwsFormatException);
    });
  });
}

Map<String, dynamic> _section(Map<String, dynamic> json, String key) {
  return json[key] as Map<String, dynamic>;
}

Map<String, dynamic> _migrations(Map<String, dynamic> json) {
  return _section(_section(json, 'database'), 'migrations');
}
