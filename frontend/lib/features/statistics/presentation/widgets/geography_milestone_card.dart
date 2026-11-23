import 'package:beenaround/app/widgets/country_flag.dart';
import 'package:flutter/material.dart';

import '../../domain/geography_milestones.dart';
import 'geography_milestone_date_formatter.dart';

/// Displays a single geographic milestone.
///
/// The milestone may be known, ambiguous or unavailable.
class GeographyMilestoneCard<T> extends StatelessWidget {
  const GeographyMilestoneCard({
    required this.title,
    required this.icon,
    required this.milestone,
    required this.destinationName,
    this.destinationCountryCode,
    this.destinationSubtitle,
    super.key,
  });

  final String title;
  final IconData icon;
  final GeographicMilestone<T> milestone;

  final String Function(T) destinationName;
  final String Function(T)? destinationSubtitle;
  final String Function(T)? destinationCountryCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final destination = milestone.destination;

    final isKnown = milestone.isKnown && destination != null;

    final name = isKnown
        ? destinationName(destination)
        : milestone.isAmbiguous
        ? 'Date uncertain'
        : 'Not available yet';

    final subtitle = isKnown && destinationSubtitle != null
        ? destinationSubtitle!(destination)
        : null;

    final dateLabel = GeographyMilestoneDateFormatter.format(milestone);
    final countryCode = isKnown && destinationCountryCode != null
        ? destinationCountryCode!(destination)
        : null;

    return Container(
      key: Key('geographyMilestone_$title'),
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 180),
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
              Icon(icon, size: 23, color: colors.primary),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (countryCode != null && countryCode.isNotEmpty) ...[
                CountryFlag(
                  countryCode: countryCode,
                  size: 34,
                  showBackground: false,
                ),
                const SizedBox(width: 10),
              ],

              Expanded(
                child: Text(
                  name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),

          if (subtitle != null) ...[
            const SizedBox(height: 4),

            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],

          const SizedBox(height: 12),

          Text(
            dateLabel,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isKnown ? colors.primary : colors.onSurfaceVariant,
              fontWeight: isKnown ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}
