import 'package:flutter/material.dart';

import '../../../../app/widgets/country_flag.dart';
import '../../domain/geography_personal_details.dart';

/// Compact preview of the authenticated user's global wishlist.
///
/// Country and city entries remain independent.
class GeographyWishlistCard extends StatelessWidget {
  const GeographyWishlistCard({required this.wishlist, super.key});

  final GeographyWishlistStatistics wishlist;

  static const _previewLimit = 5;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final countries = wishlist.countries
        .take(_previewLimit)
        .toList(growable: false);

    final cities = wishlist.cities.take(_previewLimit).toList(growable: false);

    final remainingCountries = wishlist.countries.length - countries.length;

    final remainingCities = wishlist.cities.length - cities.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TRAVEL WISHLIST',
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
          child: wishlist.isEmpty
              ? const _EmptyWishlist()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${wishlist.countryCount} '
                      '${_plural(wishlist.countryCount, 'country', 'countries')}'
                      ' · '
                      '${wishlist.cityCount} '
                      '${_plural(wishlist.cityCount, 'city', 'cities')}',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 24),

                    if (countries.isNotEmpty) ...[
                      _SectionLabel(label: 'COUNTRIES'),

                      const SizedBox(height: 14),

                      for (
                        var index = 0;
                        index < countries.length;
                        index++
                      ) ...[
                        if (index > 0) const SizedBox(height: 14),

                        _WishlistDestinationRow(
                          countryCode: countries[index].countryCode,
                          name: countries[index].countryName,
                        ),
                      ],

                      if (remainingCountries > 0) ...[
                        const SizedBox(height: 14),

                        Text(
                          '+ $remainingCountries more '
                          '${_plural(remainingCountries, 'country', 'countries')}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],

                    if (countries.isNotEmpty && cities.isNotEmpty)
                      const SizedBox(height: 28),

                    if (cities.isNotEmpty) ...[
                      _SectionLabel(label: 'CITIES'),

                      const SizedBox(height: 14),

                      for (var index = 0; index < cities.length; index++) ...[
                        if (index > 0) const SizedBox(height: 14),

                        _WishlistDestinationRow(
                          countryCode: cities[index].countryCode,
                          name: cities[index].cityName,
                          subtitle: cities[index].countryName,
                        ),
                      ],

                      if (remainingCities > 0) ...[
                        const SizedBox(height: 14),

                        Text(
                          '+ $remainingCities more '
                          '${_plural(remainingCities, 'city', 'cities')}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Text(
      label,
      style: theme.textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: colors.onSurfaceVariant,
      ),
    );
  }
}

class _WishlistDestinationRow extends StatelessWidget {
  const _WishlistDestinationRow({
    required this.countryCode,
    required this.name,
    this.subtitle,
  });

  final String countryCode;
  final String name;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CountryFlag(countryCode: countryCode, size: 32, showBackground: false),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),

              if (subtitle != null) ...[
                const SizedBox(height: 3),

                Text(
                  subtitle!,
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

class _EmptyWishlist extends StatelessWidget {
  const _EmptyWishlist();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.favorite_border_rounded,
              size: 34,
              color: colors.onSurfaceVariant,
            ),

            const SizedBox(height: 12),

            Text(
              'Your wishlist is empty',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 6),

            Text(
              'Save places you would like to visit in Explore.',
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
