import 'package:beenaround/app/widgets/country_flag.dart';
import 'package:flutter/material.dart';

/// One row within a geographic visit ranking.
class GeographyRankingEntry {
  const GeographyRankingEntry({
    required this.id,
    required this.name,
    required this.visitCount,
    this.countryCode,
    this.subtitle,
  });

  final String id;
  final String name;
  final int visitCount;
  final String? countryCode;
  final String? subtitle;
}

/// Displays a ranked list of geographic destinations.
///
/// Entries are expected to be ordered by the backend.
/// The widget only calculates relative bar widths for presentation.
class GeographyRankingCard extends StatelessWidget {
  const GeographyRankingCard({
    required this.title,
    required this.entries,
    required this.emptyMessage,
    super.key,
  });

  final String title;
  final List<GeographyRankingEntry> entries;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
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
          child: entries.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      emptyMessage,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : _RankingEntries(entries: entries),
        ),
      ],
    );
  }
}

class _RankingEntries extends StatelessWidget {
  const _RankingEntries({required this.entries});

  final List<GeographyRankingEntry> entries;

  @override
  Widget build(BuildContext context) {
    final maximumVisits = entries.fold<int>(
      0,
      (maximum, entry) =>
          entry.visitCount > maximum ? entry.visitCount : maximum,
    );

    return Column(
      children: [
        for (var index = 0; index < entries.length; index++) ...[
          if (index > 0) const SizedBox(height: 24),

          _RankingRow(
            position: index + 1,
            entry: entries[index],
            maximumVisits: maximumVisits,
          ),
        ],
      ],
    );
  }
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({
    required this.position,
    required this.entry,
    required this.maximumVisits,
  });

  final int position;
  final GeographyRankingEntry entry;
  final int maximumVisits;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final progress = maximumVisits > 0
        ? (entry.visitCount / maximumVisits).clamp(0.0, 1.0)
        : 0.0;

    final visitLabel = entry.visitCount == 1 ? 'visit' : 'visits';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 32,
              child: Text(
                position.toString().padLeft(2, '0'),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),

            const SizedBox(width: 8),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (entry.countryCode != null &&
                          entry.countryCode!.isNotEmpty) ...[
                        CountryFlag(
                          countryCode: entry.countryCode!,
                          size: 30,
                          showBackground: false,
                        ),
                        const SizedBox(width: 8),
                      ],

                      Expanded(
                        child: Text(
                          entry.name,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (entry.subtitle != null) ...[
                    const SizedBox(height: 2),

                    Text(
                      entry.subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(width: 8),

            Text(
              '${entry.visitCount} $visitLabel',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            key: Key('geographyRankingProgress_${entry.id}'),
            value: progress,
            minHeight: 8,
            color: colors.primary,
            backgroundColor: colors.primary.withValues(alpha: 0.12),
          ),
        ),
      ],
    );
  }
}
