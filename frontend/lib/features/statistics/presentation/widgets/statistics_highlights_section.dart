import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/statistics_highlights_cubit.dart';
import '../../application/statistics_highlights_state.dart';
import '../../domain/statistics_highlights.dart';
import '../../domain/statistics_repository.dart';

import 'statistics_highlight_card.dart';
import 'statistics_tab_selector.dart';

enum _HighlightsCategory { geography, aviation, trips }

class StatisticsHighlightsSection extends StatelessWidget {
  const StatisticsHighlightsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => StatisticsHighlightsCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _HighlightsContent(),
    );
  }
}

class _HighlightsContent extends StatefulWidget {
  const _HighlightsContent();

  @override
  State<_HighlightsContent> createState() => _HighlightsContentState();
}

class _HighlightsContentState extends State<_HighlightsContent> {
  _HighlightsCategory _selectedCategory = _HighlightsCategory.geography;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StatisticsHighlightsCubit, StatisticsHighlightsState>(
      builder: (context, state) {
        if (state.isLoading && state.highlights == null) {
          return const SizedBox(
            height: 220,
            child: AppLoadingState(message: 'Loading travel highlights...'),
          );
        }

        if (state.hasError) {
          return AppErrorState(
            message: state.errorMessage ?? 'Unable to load travel highlights.',
            onRetry: context.read<StatisticsHighlightsCubit>().refresh,
          );
        }

        final highlights = state.highlights;

        if (highlights == null) {
          return const SizedBox(height: 220, child: AppLoadingState());
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatisticsTabSelector<_HighlightsCategory>(
              tabs: const [
                StatisticsTab(
                  value: _HighlightsCategory.geography,
                  label: 'Geography',
                ),
                StatisticsTab(
                  value: _HighlightsCategory.aviation,
                  label: 'Aviation',
                ),
                StatisticsTab(value: _HighlightsCategory.trips, label: 'Trips'),
              ],
              selected: _selectedCategory,
              onChanged: (category) {
                setState(() {
                  _selectedCategory = category;
                });
              },
            ),

            const SizedBox(height: 18),

            switch (_selectedCategory) {
              _HighlightsCategory.geography => _GeographyHighlightsContent(
                highlights: highlights.geography,
              ),
              _HighlightsCategory.aviation => _AviationHighlightsContent(
                highlights: highlights.aviation,
              ),
              _HighlightsCategory.trips => _TripsHighlightsContent(
                highlights: highlights.trips,
              ),
            },
          ],
        );
      },
    );
  }
}

class _GeographyHighlightsContent extends StatelessWidget {
  const _GeographyHighlightsContent({required this.highlights});

  final GeographyHighlights highlights;

  @override
  Widget build(BuildContext context) {
    final country = highlights.mostVisitedCountry;
    final city = highlights.mostVisitedCity;

    return _HighlightsCards(
      children: [
        StatisticsHighlightCard(
          title: 'Most Visited Country',
          value: country?.countryName ?? 'No visits yet',
          description: country == null
              ? 'Start recording your country visits'
              : _countLabel(country.visitCount, 'visit'),
          icon: Icons.public,
          countryCode: country?.countryCode,
        ),
        StatisticsHighlightCard(
          title: 'Most Visited City',
          value: city?.cityName ?? 'No visits yet',
          description: city == null
              ? 'Start recording your city visits'
              : '${city.countryCode} · '
                    '${_countLabel(city.visitCount, 'visit')}',
          icon: Icons.location_city,
          countryCode: country?.countryCode,
        ),
        StatisticsHighlightCard(
          title: 'Countries Lived In',
          value: '${highlights.countriesLivedIn}',
          description: _countLabel(highlights.countriesLivedIn, 'country'),
          icon: Icons.home_outlined,
          countryCode: country?.countryCode,
        ),
      ],
    );
  }
}

class _AviationHighlightsContent extends StatelessWidget {
  const _AviationHighlightsContent({required this.highlights});

  final AviationHighlights highlights;

  @override
  Widget build(BuildContext context) {
    final airport = highlights.mostUsedAirport;
    final airline = highlights.mostFlownAirline;
    final flight = highlights.longestFlight;

    return _HighlightsCards(
      children: [
        StatisticsHighlightCard(
          title: 'Most Used Airport',
          value: airport?.displayCode ?? 'No flights yet',
          countryCode: airport?.countryCode,
          description: airport == null
              ? 'Record a completed flight to get started'
              : '${airport.airportName} · '
                    '${_countLabel(airport.movementCount, 'movement')}',
          icon: Icons.flight_takeoff,
        ),
        StatisticsHighlightCard(
          title: 'Most Flown Airline',
          value: airline?.airlineName ?? 'No airline data',
          description: airline == null
              ? 'Add airlines to your completed flights'
              : _countLabel(airline.flightCount, 'flight'),
          icon: Icons.airlines_outlined,
        ),
        StatisticsHighlightCard(
          title: 'Longest Flight',
          value: flight?.route ?? 'No distance data',
          description: flight == null
              ? 'Completed flights with airport coordinates appear here'
              : '${flight.distanceKm.toStringAsFixed(1)} km · '
                    'estimated great-circle distance',
          icon: Icons.route_outlined,
        ),
      ],
    );
  }
}

class _TripsHighlightsContent extends StatelessWidget {
  const _TripsHighlightsContent({required this.highlights});

  final TripsHighlights highlights;

  @override
  Widget build(BuildContext context) {
    final destinations = highlights.mostDestinationsTrip;
    final flights = highlights.mostFlightsTrip;
    final longest = highlights.longestTrip;

    return _HighlightsCards(
      children: [
        StatisticsHighlightCard(
          title: 'Most Destinations',
          value: destinations?.tripName ?? 'No destinations yet',
          description: destinations == null
              ? 'Associate visits with a Trip'
              : _countLabel(destinations.destinationCount, 'destination'),
          icon: Icons.map_outlined,
        ),
        StatisticsHighlightCard(
          title: 'Most Flights',
          value: flights?.tripName ?? 'No flights yet',
          description: flights == null
              ? 'Associate flights with a Trip'
              : _countLabel(flights.flightCount, 'flight'),
          icon: Icons.flight_outlined,
        ),
        StatisticsHighlightCard(
          title: 'Longest Trip',
          value: longest?.tripName ?? 'No dated Trips yet',
          description: longest == null
              ? 'Add exact start and end dates to a Trip'
              : _countLabel(longest.durationDays, 'day'),
          icon: Icons.calendar_month_outlined,
        ),
      ],
    );
  }
}

class _HighlightsCards extends StatelessWidget {
  const _HighlightsCards({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0) const SizedBox(height: 12),
          children[index],
        ],
      ],
    );
  }
}

String _countLabel(int count, String singular) {
  final label = count == 1 ? singular : '${singular}s';
  return '$count $label';
}
