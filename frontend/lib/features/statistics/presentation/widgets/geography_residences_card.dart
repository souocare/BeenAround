import 'package:flutter/material.dart';

import '../../../../app/widgets/country_flag.dart';
import '../../domain/geography_personal_details.dart';

/// Compact summary of explicitly recorded historical residences.
class GeographyResidencesCard extends StatelessWidget {
  const GeographyResidencesCard({required this.residences, super.key});

  final GeographyResidenceStatistics residences;

  static const _previewLimit = 5;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final countries = residences.countries
        .take(_previewLimit)
        .toList(growable: false);

    final remaining = residences.countries.length - countries.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "PLACES I'VE LIVED",
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),

        const SizedBox(height: 18),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.3),
            ),
          ),
          child: residences.isEmpty
              ? const _EmptyResidences()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${residences.countryCount} '
                      '${_plural(residences.countryCount, 'country', 'countries')}'
                      ' · '
                      '${residences.cityCount} '
                      '${_plural(residences.cityCount, 'city', 'cities')}',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      '${residences.residenceCount} '
                      '${_plural(residences.residenceCount, 'residence record', 'residence records')}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),

                    const SizedBox(height: 24),

                    for (var index = 0; index < countries.length; index++) ...[
                      if (index > 0) const SizedBox(height: 18),

                      _ResidenceCountryRow(country: countries[index]),
                    ],

                    if (remaining > 0) ...[
                      const SizedBox(height: 20),

                      Text(
                        '+ $remaining more '
                        '${_plural(remaining, 'country', 'countries')}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _ResidenceCountryRow extends StatelessWidget {
  const _ResidenceCountryRow({required this.country});

  final ResidenceCountrySummary country;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CountryFlag(
          countryCode: country.countryCode,
          size: 32,
          showBackground: false,
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                country.countryName,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),

              if (country.cities.isNotEmpty) ...[
                const SizedBox(height: 4),

                Text(
                  country.cities.map((city) => city.cityName).join(' · '),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyResidences extends StatelessWidget {
  const _EmptyResidences();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.home_outlined, size: 34, color: colors.onSurfaceVariant),

            const SizedBox(height: 12),

            Text(
              'No residences recorded yet',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 6),

            Text(
              'Places where you have lived will appear here.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

String _plural(int count, String singular, String plural) {
  return count == 1 ? singular : plural;
}
