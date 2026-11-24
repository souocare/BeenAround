import 'package:beenaround/features/statistics/presentation/widgets/trip_record_date_formatter.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('formats year precision without inventing a day', (tester) async {
    late String? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            result = TripRecordDateFormatter.formatPartialDate(
              context,
              date: DateTime(2024, 1, 1),
              precision: 'year',
            );

            return const SizedBox();
          },
        ),
      ),
    );

    expect(result, '2024');
  });

  testWidgets('formats month precision', (tester) async {
    late String? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            result = TripRecordDateFormatter.formatPartialDate(
              context,
              date: DateTime(2025, 6, 1),
              precision: 'month',
            );

            return const SizedBox();
          },
        ),
      ),
    );

    expect(result, 'June 2025');
  });

  testWidgets('formats day precision', (tester) async {
    late String? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            result = TripRecordDateFormatter.formatPartialDate(
              context,
              date: DateTime(2025, 6, 10),
              precision: 'day',
            );

            return const SizedBox();
          },
        ),
      ),
    );

    expect(result, isNotNull);
    expect(result, contains('10'));
    expect(result, contains('2025'));
  });

  testWidgets('returns null for unknown dates', (tester) async {
    late String? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            result = TripRecordDateFormatter.formatPartialDate(
              context,
              date: null,
              precision: null,
            );

            return const SizedBox();
          },
        ),
      ),
    );

    expect(result, isNull);
  });

  testWidgets('formats exact date ranges', (tester) async {
    late String result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            result = TripRecordDateFormatter.formatExactRange(
              context,
              startedOn: DateTime(2025, 5, 10),
              endedOn: DateTime(2025, 5, 11),
            );

            return const SizedBox();
          },
        ),
      ),
    );

    expect(result, contains('10'));
    expect(result, contains('11'));
    expect(result, contains('2025'));
  });

  testWidgets('formats a single-day Trip as one date', (tester) async {
    late String result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            result = TripRecordDateFormatter.formatExactRange(
              context,
              startedOn: DateTime(2025, 9, 1),
              endedOn: DateTime(2025, 9, 1),
            );

            return const SizedBox();
          },
        ),
      ),
    );

    expect(result, isNot(contains('–')));
  });
  testWidgets('shows both years when a Trip crosses years', (tester) async {
    late String result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            result = TripRecordDateFormatter.formatExactRange(
              context,
              startedOn: DateTime(2024, 12, 29),
              endedOn: DateTime(2025, 1, 3),
            );

            return const SizedBox();
          },
        ),
      ),
    );

    expect(result, contains('2024'));
    expect(result, contains('2025'));
    expect(result, contains('29'));
    expect(result, contains('3'));
  });
  testWidgets('does not invent dates for unknown precision', (tester) async {
    late String? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            result = TripRecordDateFormatter.formatPartialDate(
              context,
              date: DateTime(2025, 6, 10),
              precision: 'unknown',
            );

            return const SizedBox();
          },
        ),
      ),
    );

    expect(result, isNull);
  });
}
