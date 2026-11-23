import 'package:flutter/material.dart';

import '../../../../app/widgets/country_flag.dart';
import '../../domain/aviation_flight_records.dart';
import '../../domain/aviation_rankings.dart';

class AviationFlightRecordCard extends StatelessWidget {
  const AviationFlightRecordCard({
    required this.title,
    required this.icon,
    required this.record,
    required this.value,
    super.key,
  });

  final String title;
  final IconData icon;
  final AviationFlightRecord? record;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: colors.primary, size: 22),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          if (record == null)
            Text(
              'No record available',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else ...[
            _FlightRecordRoute(
              departure: record!.departureAirport,
              arrival: record!.arrivalAirport,
            ),

            const SizedBox(height: 22),

            Text(
              value ?? '—',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),

            const SizedBox(height: 10),

            _FlightRecordDate(departureOn: record!.departureOn),
          ],
        ],
      ),
    );
  }
}

class _FlightRecordRoute extends StatelessWidget {
  const _FlightRecordRoute({required this.departure, required this.arrival});

  final AviationAirport departure;
  final AviationAirport arrival;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: [
        _FlightRecordAirport(airport: departure),

        Icon(
          Icons.arrow_forward_rounded,
          size: 22,
          color: Theme.of(context).colorScheme.primary,
        ),

        _FlightRecordAirport(airport: arrival),
      ],
    );
  }
}

class _FlightRecordAirport extends StatelessWidget {
  const _FlightRecordAirport({required this.airport});

  final AviationAirport airport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (airport.hasCountry) ...[
          CountryFlag(
            countryCode: airport.countryCode!,
            size: 28,
            showBackground: false,
          ),

          const SizedBox(width: 7),
        ],

        Text(
          airport.airportCode,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _FlightRecordDate extends StatelessWidget {
  const _FlightRecordDate({required this.departureOn});

  final String departureOn;

  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(departureOn);

    final formattedDate = date == null
        ? departureOn
        : MaterialLocalizations.of(context).formatMediumDate(date);

    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.calendar_today_outlined,
          size: 15,
          color: theme.colorScheme.onSurfaceVariant,
        ),

        const SizedBox(width: 7),

        Flexible(
          child: Text(
            formattedDate,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
