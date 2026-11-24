import 'package:flutter/material.dart';

class TripRecordDateFormatter {
  const TripRecordDateFormatter._();

  static String? formatPartialDate(
    BuildContext context, {
    required DateTime? date,
    required String? precision,
  }) {
    if (date == null || precision == null) {
      return null;
    }

    final localization = MaterialLocalizations.of(context);

    return switch (precision) {
      'year' => '${date.year}',
      'month' => localization.formatMonthYear(date),
      'day' => _formatExactDate(context, date),
      _ => null,
    };
  }

  static String formatExactRange(
    BuildContext context, {
    required DateTime startedOn,
    required DateTime endedOn,
  }) {
    if (DateUtils.isSameDay(startedOn, endedOn)) {
      return _formatExactDate(context, startedOn);
    }

    final localization = MaterialLocalizations.of(context);

    final start = localization.formatMediumDate(startedOn);
    final end = localization.formatMediumDate(endedOn);

    // Both dates belong to the same year.
    if (startedOn.year == endedOn.year) {
      return '$start – $end, ${endedOn.year}';
    }

    // Different years must both be displayed.
    return '${_formatExactDate(context, startedOn)} – '
        '${_formatExactDate(context, endedOn)}';
  }

  static String _formatExactDate(BuildContext context, DateTime date) {
    final localization = MaterialLocalizations.of(context);

    return '${localization.formatMediumDate(date)}, ${date.year}';
  }
}
