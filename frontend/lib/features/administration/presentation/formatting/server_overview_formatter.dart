/// Formats server overview values for administrative presentation.
///
/// The backend remains authoritative for all metrics. This formatter
/// performs presentation-only conversions and preserves the distinction
/// between unavailable values and valid zero values.
///
/// Administrative timestamps are displayed in UTC.
abstract final class ServerOverviewFormatter {
  static const unavailable = 'Unavailable';

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static const _sizeUnits = ['B', 'KiB', 'MiB', 'GiB', 'TiB', 'PiB', 'EiB'];

  /// Formats a non-negative count using thousands separators.
  ///
  /// Examples:
  /// 0 -> 0
  /// 1234 -> 1,234
  /// null -> Unavailable
  static String formatCount(int? value) {
    if (value == null) {
      return unavailable;
    }

    _validateNonNegative(value, 'value');

    return value.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
  }

  /// Formats the server-confirmed process uptime.
  ///
  /// Seconds are omitted once the uptime reaches one day.
  /// The value is not extrapolated using the client clock.
  static String formatUptime(int? seconds) {
    if (seconds == null) {
      return unavailable;
    }

    _validateNonNegative(seconds, 'seconds');

    final duration = Duration(seconds: seconds);

    final days = duration.inDays;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;
    final remainingSeconds = duration.inSeconds % 60;

    final parts = <String>[
      if (days > 0) '${days}d',
      if (hours > 0) '${hours}h',
      if (minutes > 0) '${minutes}m',
      if (days == 0 && remainingSeconds > 0) '${remainingSeconds}s',
    ];

    if (parts.isEmpty) {
      return '0s';
    }

    return parts.join(' ');
  }

  /// Formats the reported database size using binary units.
  ///
  /// For SQLite, the reported size represents the main database file,
  /// excluding auxiliary WAL and SHM files.
  static String formatDatabaseSize(int? bytes) {
    if (bytes == null) {
      return unavailable;
    }

    _validateNonNegative(bytes, 'bytes');

    if (bytes < 1024) {
      return '$bytes B';
    }

    var value = bytes.toDouble();
    var unitIndex = 0;

    while (value >= 1024 && unitIndex < _sizeUnits.length - 1) {
      value /= 1024;
      unitIndex++;
    }

    final formatted = value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');

    return '$formatted ${_sizeUnits[unitIndex]}';
  }

  /// Formats an administrative timestamp in UTC.
  ///
  /// Unlike personal travel dates, administrative timestamps represent
  /// exact instants and must not depend on the device's local timezone.
  static String formatTimestamp(DateTime? value) {
    if (value == null) {
      return unavailable;
    }

    final utc = value.toUtc();

    final month = _months[utc.month - 1];

    final hours = _twoDigits(utc.hour);
    final minutes = _twoDigits(utc.minute);
    final seconds = _twoDigits(utc.second);

    return '${utc.day} $month ${utc.year}, '
        '$hours:$minutes:$seconds UTC';
  }

  /// Formats migration revision identifiers without truncation.
  ///
  /// A null list indicates unavailable information. An empty list
  /// indicates that inspection succeeded but found no revisions.
  static String formatRevisions(List<String>? revisions) {
    if (revisions == null) {
      return unavailable;
    }

    if (revisions.isEmpty) {
      return 'None';
    }

    return revisions.join('\n');
  }

  static String _twoDigits(int value) {
    return value.toString().padLeft(2, '0');
  }

  static void _validateNonNegative(int value, String name) {
    if (value < 0) {
      throw ArgumentError.value(value, name, 'Must be non-negative');
    }
  }
}
