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
      'day' => localization.formatMediumDate(date),
      _ => null,
    };
  }

  static String formatExactRange(
    BuildContext context, {
    required DateTime startedOn,
    required DateTime endedOn,
  }) {
    final localization = MaterialLocalizations.of(context);

    final start = localization.formatMediumDate(startedOn);
    final end = localization.formatMediumDate(endedOn);

    if (DateUtils.isSameDay(startedOn, endedOn)) {
      return start;
    }

    return '$start – $end';
  }
}
