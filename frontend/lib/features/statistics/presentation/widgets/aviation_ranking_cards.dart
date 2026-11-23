import 'package:flutter/material.dart';

import '../../../../app/widgets/country_flag.dart';
import '../../domain/aviation_rankings.dart';

class _RankingCard extends StatelessWidget {
  const _RankingCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: child,
    );
  }
}

class _RankingHeading extends StatelessWidget {
  const _RankingHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _RankingEmptyState extends StatelessWidget {
  const _RankingEmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

String _plural(int count, String singular, String plural) {
  return count == 1 ? singular : plural;
}

class AviationAirportRankingCard extends StatelessWidget {
  const AviationAirportRankingCard({required this.airports, super.key});

  final List<AviationAirportRanking> airports;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _RankingHeading(title: 'MOST USED AIRPORTS'),

        const SizedBox(height: 18),

        _RankingCard(
          child: airports.isEmpty
              ? const _RankingEmptyState(
                  message: 'No airport activity recorded yet.',
                )
              : Column(
                  children: [
                    for (var index = 0; index < airports.length; index++) ...[
                      if (index > 0) const SizedBox(height: 20),

                      _AirportRankingRow(airport: airports[index]),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _AirportRankingRow extends StatelessWidget {
  const _AirportRankingRow({required this.airport});

  final AviationAirportRanking airport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (airport.hasCountry) ...[
          CountryFlag(
            countryCode: airport.countryCode!,
            size: 32,
            showBackground: false,
          ),

          const SizedBox(width: 12),
        ] else ...[
          Icon(Icons.flight_outlined, size: 28, color: colors.onSurfaceVariant),

          const SizedBox(width: 16),
        ],

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                airport.airportCode,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 3),

              Text(
                airport.airportName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),

              const SizedBox(height: 5),

              Text(
                '${airport.movementCount} '
                '${_plural(airport.movementCount, 'movement', 'movements')}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class AviationAirlineRankingCard extends StatelessWidget {
  const AviationAirlineRankingCard({required this.airlines, super.key});

  final List<AviationAirlineRanking> airlines;

  @override
  Widget build(BuildContext context) {
    final maximum = airlines.fold<int>(
      0,
      (current, airline) =>
          airline.flightCount > current ? airline.flightCount : current,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _RankingHeading(title: 'MOST FLOWN AIRLINES'),

        const SizedBox(height: 18),

        _RankingCard(
          child: airlines.isEmpty
              ? const _RankingEmptyState(message: 'No airlines recorded yet.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var index = 0; index < airlines.length; index++) ...[
                      if (index > 0) const SizedBox(height: 22),

                      _AirlineRankingRow(
                        airline: airlines[index],
                        maximum: maximum,
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _AirlineRankingRow extends StatelessWidget {
  const _AirlineRankingRow({required this.airline, required this.maximum});

  final AviationAirlineRanking airline;
  final int maximum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final progress = maximum > 0
        ? (airline.flightCount / maximum).clamp(0.0, 1.0)
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                airline.airlineName,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),

            const SizedBox(width: 12),

            Text(
              '${airline.flightCount} '
              '${_plural(airline.flightCount, 'flight', 'flights')}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: colors.primary.withValues(alpha: 0.12),
            color: colors.primary,
          ),
        ),
      ],
    );
  }
}

class AviationRouteRankingCard extends StatelessWidget {
  const AviationRouteRankingCard({required this.routes, super.key});

  final List<AviationRouteRanking> routes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _RankingHeading(title: 'MOST FLOWN ROUTES'),

        const SizedBox(height: 18),

        _RankingCard(
          child: routes.isEmpty
              ? const _RankingEmptyState(
                  message: 'No flight routes recorded yet.',
                )
              : Column(
                  children: [
                    for (var index = 0; index < routes.length; index++) ...[
                      if (index > 0) const SizedBox(height: 22),

                      _RouteRankingRow(route: routes[index]),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _RouteRankingRow extends StatelessWidget {
  const _RouteRankingRow({required this.route});

  final AviationRouteRanking route;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _RouteAirportLabel(airport: route.firstAirport),

            Icon(Icons.swap_horiz_rounded, size: 22, color: colors.primary),

            _RouteAirportLabel(airport: route.secondAirport),
          ],
        ),

        const SizedBox(height: 8),

        Text(
          '${route.flightCount} '
          '${_plural(route.flightCount, 'flight', 'flights')}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _RouteAirportLabel extends StatelessWidget {
  const _RouteAirportLabel({required this.airport});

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
            size: 27,
            showBackground: false,
          ),

          const SizedBox(width: 6),
        ],

        Text(
          airport.airportCode,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
