import '../../domain/geography_milestones.dart';

/// Formats geographic milestone dates without timezone conversions.
///
/// Milestone dates are civil dates, not UTC timestamps.
/// Their declared precision must always be preserved.
class GeographyMilestoneDateFormatter {
  const GeographyMilestoneDateFormatter._();

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String format<T>(GeographicMilestone<T> milestone) {
    if (milestone.isAmbiguous) {
      return 'Multiple destinations have overlapping dates';
    }

    if (milestone.isUnavailable) {
      return 'No recorded visits yet';
    }

    final recordedDate = milestone.recordedDate;
    final precision = milestone.precision;

    if (recordedDate != null && precision != null) {
      return formatDate(recordedDate, precision);
    }

    final earliest = milestone.earliestPossible;
    final latest = milestone.latestPossible;

    if (earliest == null || latest == null) {
      return 'Date unavailable';
    }

    return 'Possibly between ${_formatExactDate(earliest)} '
        'and ${_formatExactDate(latest)}';
  }

  static String formatDate(DateTime value, GeographicDatePrecision precision) {
    return switch (precision) {
      GeographicDatePrecision.year => '${value.year}',
      GeographicDatePrecision.month =>
        '${_months[value.month - 1]} ${value.year}',
      GeographicDatePrecision.day => _formatExactDate(value),
    };
  }

  static String _formatExactDate(DateTime value) {
    return '${value.day} ${_months[value.month - 1]} ${value.year}';
  }
}
