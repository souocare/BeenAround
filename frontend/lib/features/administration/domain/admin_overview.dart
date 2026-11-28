/// Connectivity status of the application API.
enum AdminApiHealth {
  operational;

  static AdminApiHealth fromJson(String value) {
    return switch (value) {
      'operational' => AdminApiHealth.operational,
      _ => throw const FormatException('Invalid API health status.'),
    };
  }
}

/// Connectivity status of the instance database.
enum AdminDatabaseHealth {
  operational,
  unavailable;

  static AdminDatabaseHealth fromJson(String value) {
    return switch (value) {
      'operational' => AdminDatabaseHealth.operational,
      'unavailable' => AdminDatabaseHealth.unavailable,
      _ => throw const FormatException('Invalid database health status.'),
    };
  }
}

/// Compatibility between installed and available database revisions.
enum AdminMigrationStatus {
  upToDate,
  behind,
  unversioned,
  mismatch,
  unknown;

  static AdminMigrationStatus fromJson(String value) {
    return switch (value) {
      'up_to_date' => AdminMigrationStatus.upToDate,
      'behind' => AdminMigrationStatus.behind,
      'unversioned' => AdminMigrationStatus.unversioned,
      'mismatch' => AdminMigrationStatus.mismatch,
      'unknown' => AdminMigrationStatus.unknown,
      _ => throw const FormatException('Invalid database migration status.'),
    };
  }
}

/// Application identity and process runtime information.
class AdminApplicationOverview {
  const AdminApplicationOverview({
    required this.name,
    required this.version,
    required this.environment,
    required this.startedAt,
    required this.uptimeSeconds,
  });

  final String name;
  final String version;
  final String environment;

  /// UTC timestamp of the application process startup.
  final DateTime? startedAt;

  /// Process uptime, measured independently of wall-clock changes.
  final int? uptimeSeconds;

  factory AdminApplicationOverview.fromJson(Map<String, dynamic> json) {
    return AdminApplicationOverview(
      name: _readString(json, 'name'),
      version: _readString(json, 'version'),
      environment: _readString(json, 'environment'),
      startedAt: _readNullableDateTime(json, 'started_at'),
      uptimeSeconds: _readNullableCount(json, 'uptime_seconds'),
    );
  }
}

/// Application and database connectivity information.
class AdminHealthOverview {
  const AdminHealthOverview({required this.api, required this.database});

  final AdminApiHealth api;
  final AdminDatabaseHealth database;

  factory AdminHealthOverview.fromJson(Map<String, dynamic> json) {
    return AdminHealthOverview(
      api: AdminApiHealth.fromJson(_readString(json, 'api')),
      database: AdminDatabaseHealth.fromJson(_readString(json, 'database')),
    );
  }
}

/// Database migration diagnostics.
///
/// A null revision list indicates unavailable information.
/// An empty revision list indicates that no revisions were found.
class AdminMigrationOverview {
  AdminMigrationOverview({
    required this.status,
    required List<String>? currentRevisions,
    required List<String>? expectedRevisions,
  }) : currentRevisions = currentRevisions == null
           ? null
           : List<String>.unmodifiable(currentRevisions),
       expectedRevisions = expectedRevisions == null
           ? null
           : List<String>.unmodifiable(expectedRevisions);

  final AdminMigrationStatus status;
  final List<String>? currentRevisions;
  final List<String>? expectedRevisions;

  factory AdminMigrationOverview.fromJson(Map<String, dynamic> json) {
    return AdminMigrationOverview(
      status: AdminMigrationStatus.fromJson(_readString(json, 'status')),
      currentRevisions: _readNullableStringList(json, 'current_revisions'),
      expectedRevisions: _readNullableStringList(json, 'expected_revisions'),
    );
  }
}

/// Non-sensitive database storage and migration information.
class AdminDatabaseOverview {
  const AdminDatabaseOverview({
    required this.engine,
    required this.sizeBytes,
    required this.migrations,
  });

  final String engine;

  /// Physical database size, when available.
  ///
  /// For SQLite, this represents the primary database file only.
  final int? sizeBytes;

  final AdminMigrationOverview migrations;

  factory AdminDatabaseOverview.fromJson(Map<String, dynamic> json) {
    return AdminDatabaseOverview(
      engine: _readString(json, 'engine'),
      sizeBytes: _readNullableCount(json, 'size_bytes'),
      migrations: AdminMigrationOverview.fromJson(
        _readObject(json, 'migrations'),
      ),
    );
  }
}

/// Instance-wide account counts.
class AdminUsersOverview {
  const AdminUsersOverview({
    required this.registeredCount,
    required this.activeCount,
    required this.inactiveCount,
    required this.adminCount,
    required this.activeAdminCount,
  });

  final int registeredCount;

  /// Enabled accounts, not necessarily currently online.
  final int activeCount;

  final int inactiveCount;

  /// All accounts with administrator privileges.
  final int adminCount;

  /// Enabled accounts with administrator privileges.
  final int activeAdminCount;

  factory AdminUsersOverview.fromJson(Map<String, dynamic> json) {
    return AdminUsersOverview(
      registeredCount: _readCount(json, 'registered_count'),
      activeCount: _readCount(json, 'active_count'),
      inactiveCount: _readCount(json, 'inactive_count'),
      adminCount: _readCount(json, 'admin_count'),
      activeAdminCount: _readCount(json, 'active_admin_count'),
    );
  }
}

/// Instance-wide authentication session counts.
class AdminSessionsOverview {
  const AdminSessionsOverview({required this.activeCount});

  /// Non-revoked, non-expired sessions belonging to enabled accounts.
  final int activeCount;

  factory AdminSessionsOverview.fromJson(Map<String, dynamic> json) {
    return AdminSessionsOverview(activeCount: _readCount(json, 'active_count'));
  }
}

/// Instance-wide counts of independently stored travel records.
///
/// These counts do not represent unique destinations or Trip associations.
class AdminTravelRecordsOverview {
  const AdminTravelRecordsOverview({
    required this.countryVisitsCount,
    required this.cityVisitsCount,
    required this.flightsCount,
    required this.tripsCount,
  });

  final int countryVisitsCount;
  final int cityVisitsCount;
  final int flightsCount;
  final int tripsCount;

  factory AdminTravelRecordsOverview.fromJson(Map<String, dynamic> json) {
    return AdminTravelRecordsOverview(
      countryVisitsCount: _readCount(json, 'country_visits_count'),
      cityVisitsCount: _readCount(json, 'city_visits_count'),
      flightsCount: _readCount(json, 'flights_count'),
      tripsCount: _readCount(json, 'trips_count'),
    );
  }
}

/// Privacy-conscious aggregate information about a BeenAround installation.
///
/// Administrative overview data does not expose personal travel records.
///
/// Unavailable aggregate sections are represented by null, never by
/// fabricated zero counts.
class AdminOverview {
  const AdminOverview({
    required this.generatedAt,
    required this.application,
    required this.health,
    required this.database,
    required this.users,
    required this.sessions,
    required this.travelRecords,
  });

  final DateTime generatedAt;
  final AdminApplicationOverview application;
  final AdminHealthOverview health;
  final AdminDatabaseOverview database;

  final AdminUsersOverview? users;
  final AdminSessionsOverview? sessions;
  final AdminTravelRecordsOverview? travelRecords;

  factory AdminOverview.fromJson(Map<String, dynamic> json) {
    return AdminOverview(
      generatedAt: _readDateTime(json, 'generated_at'),
      application: AdminApplicationOverview.fromJson(
        _readObject(json, 'application'),
      ),
      health: AdminHealthOverview.fromJson(_readObject(json, 'health')),
      database: AdminDatabaseOverview.fromJson(_readObject(json, 'database')),
      users: _readNullableObject(json, 'users', AdminUsersOverview.fromJson),
      sessions: _readNullableObject(
        json,
        'sessions',
        AdminSessionsOverview.fromJson,
      ),
      travelRecords: _readNullableObject(
        json,
        'travel_records',
        AdminTravelRecordsOverview.fromJson,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// JSON contract validation
// ---------------------------------------------------------------------------

Object? _readField(Map<String, dynamic> json, String key) {
  if (!json.containsKey(key)) {
    throw FormatException('Missing administrator overview field: $key.');
  }

  return json[key];
}

T _readRequired<T>(Map<String, dynamic> json, String key) {
  final value = _readField(json, key);

  if (value is! T) {
    throw FormatException('Invalid administrator overview field: $key.');
  }

  return value;
}

T? _readNullable<T>(Map<String, dynamic> json, String key) {
  final value = _readField(json, key);

  if (value == null) {
    return null;
  }

  if (value is! T) {
    throw FormatException('Invalid administrator overview field: $key.');
  }

  return value as T;
}

String _readString(Map<String, dynamic> json, String key) {
  return _readRequired<String>(json, key);
}

int _readCount(Map<String, dynamic> json, String key) {
  final value = _readRequired<int>(json, key);

  if (value < 0) {
    throw FormatException('Invalid administrator overview count: $key.');
  }

  return value;
}

int? _readNullableCount(Map<String, dynamic> json, String key) {
  final value = _readNullable<int>(json, key);

  if (value != null && value < 0) {
    throw FormatException('Invalid administrator overview count: $key.');
  }

  return value;
}

Map<String, dynamic> _readObject(Map<String, dynamic> json, String key) {
  return _readRequired<Map<String, dynamic>>(json, key);
}

T? _readNullableObject<T>(
  Map<String, dynamic> json,
  String key,
  T Function(Map<String, dynamic>) parser,
) {
  final value = _readNullable<Map<String, dynamic>>(json, key);

  return value == null ? null : parser(value);
}

DateTime _parseDateTime(String value, String key) {
  final parsed = DateTime.tryParse(value);

  // Dart represents timestamps containing an explicit UTC offset as UTC.
  // Local timestamps without timezone information are not valid here.
  if (parsed == null || !parsed.isUtc) {
    throw FormatException('Invalid administrator overview timestamp: $key.');
  }

  return parsed;
}

DateTime _readDateTime(Map<String, dynamic> json, String key) {
  return _parseDateTime(_readString(json, key), key);
}

DateTime? _readNullableDateTime(Map<String, dynamic> json, String key) {
  final value = _readNullable<String>(json, key);

  return value == null ? null : _parseDateTime(value, key);
}

List<String>? _readNullableStringList(Map<String, dynamic> json, String key) {
  final value = _readNullable<List<dynamic>>(json, key);

  if (value == null) {
    return null;
  }

  final result = <String>[];

  for (final item in value) {
    if (item is! String) {
      throw FormatException('Invalid administrator overview list: $key.');
    }

    result.add(item);
  }

  return result;
}
