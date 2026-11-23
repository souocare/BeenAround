import 'package:beenaround/app/widgets/country_flag.dart';
import 'package:beenaround/features/statistics/domain/aviation_flight_records.dart';
import 'package:beenaround/features/statistics/domain/aviation_rankings.dart';
import 'package:beenaround/features/statistics/presentation/widgets/aviation_flight_record_card.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const lisbon = AviationAirport(
  airportId: 1,
  airportName: 'Lisbon Airport',
  airportCode: 'LIS',
  countryCode: 'PT',
);

const porto = AviationAirport(
  airportId: 2,
  airportName: 'Porto Airport',
  airportCode: 'OPO',
  countryCode: 'PT',
);

const distanceRecord = AviationDistanceFlightRecord(
  flightId: '00000000-0000-0000-0000-000000000001',
  departureOn: '2025-08-01',
  departureAirport: lisbon,
  arrivalAirport: porto,
  distanceKm: 277.8,
);

Widget buildCard(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    ),
  );
}

void main() {
  testWidgets('shows route distance and departure date', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const AviationFlightRecordCard(
          title: 'LONGEST FLIGHT',
          icon: Icons.flight_takeoff_rounded,
          record: distanceRecord,
          value: '278 km',
        ),
      ),
    );

    expect(find.text('LONGEST FLIGHT'), findsOneWidget);
    expect(find.text('LIS'), findsOneWidget);
    expect(find.text('OPO'), findsOneWidget);
    expect(find.text('278 km'), findsOneWidget);

    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);

    expect(find.byIcon(Icons.calendar_today_outlined), findsOneWidget);

    final flags = tester.widgetList<CountryFlag>(find.byType(CountryFlag));

    expect(flags.length, 2);
    expect(flags.every((flag) => !flag.showBackground), isTrue);
  });

  testWidgets('supports airports without country information', (tester) async {
    const unknownAirport = AviationAirport(
      airportId: 101,
      airportName: 'Unknown Airport',
      airportCode: 'TEST-101',
      countryCode: null,
    );

    const record = AviationDistanceFlightRecord(
      flightId: '00000000-0000-0000-0000-000000000002',
      departureOn: '2025-09-01',
      departureAirport: lisbon,
      arrivalAirport: unknownAirport,
      distanceKm: 500.0,
    );

    await tester.pumpWidget(
      buildCard(
        const AviationFlightRecordCard(
          title: 'SHORTEST FLIGHT',
          icon: Icons.flight_land_rounded,
          record: record,
          value: '500 km',
        ),
      ),
    );

    expect(find.text('LIS'), findsOneWidget);
    expect(find.text('TEST-101'), findsOneWidget);

    // Only Lisbon has a known country.
    expect(find.byType(CountryFlag), findsOneWidget);
  });

  testWidgets('shows an unavailable record without inventing values', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildCard(
        const AviationFlightRecordCard(
          title: 'LONGEST FLIGHT TIME',
          icon: Icons.schedule_rounded,
          record: null,
          value: null,
        ),
      ),
    );

    expect(find.text('LONGEST FLIGHT TIME'), findsOneWidget);
    expect(find.text('No record available'), findsOneWidget);

    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
    expect(find.byIcon(Icons.calendar_today_outlined), findsNothing);
  });
  testWidgets('shows a duration record with the correct route', (tester) async {
    const record = AviationDurationFlightRecord(
      flightId: '00000000-0000-0000-0000-000000000003',
      departureOn: '2025-08-05',
      departureAirport: porto,
      arrivalAirport: lisbon,
      durationMinutes: 55,
    );

    await tester.pumpWidget(
      buildCard(
        const AviationFlightRecordCard(
          title: 'SHORTEST FLIGHT TIME',
          icon: Icons.timelapse_rounded,
          record: record,
          value: '55m',
        ),
      ),
    );

    expect(find.text('SHORTEST FLIGHT TIME'), findsOneWidget);
    expect(find.text('OPO'), findsOneWidget);
    expect(find.text('LIS'), findsOneWidget);
    expect(find.text('55m'), findsOneWidget);
  });
}
