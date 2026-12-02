import 'package:flutter/material.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../domain/personal_import_summary.dart';

class PersonalImportSummaryCard extends StatelessWidget {
  const PersonalImportSummaryCard({
    required this.summary,
    this.completed = false,
    super.key,
  });

  final PersonalImportSummary summary;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: colors.outline.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _SummaryMetric(
                  value: summary.newRecords,
                  label: completed ? 'Imported' : 'New records',
                  color: colors.primary,
                ),
              ),
              Expanded(
                child: _SummaryMetric(
                  value: summary.unchangedRecords,
                  label: 'Unchanged',
                  color: colors.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: _SummaryMetric(
                  value: summary.newAssociations,
                  label: completed ? 'Links added' : 'New associations',
                  color: colors.primary,
                ),
              ),
              Expanded(
                child: _SummaryMetric(
                  value: summary.conflictingRecords,
                  label: 'Conflicts',
                  color: summary.conflictingRecords > 0
                      ? colors.error
                      : colors.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          _RecordCountsHeader(completed: completed),
          const SizedBox(height: AppSpacing.sm),
          _RecordCountsRow(
            label: 'Country visits',
            counts: summary.countryVisits,
          ),
          _RecordCountsRow(label: 'City visits', counts: summary.cityVisits),
          _RecordCountsRow(label: 'Flights', counts: summary.flights),
          _RecordCountsRow(label: 'Trips', counts: summary.trips),
          _RecordCountsRow(label: 'Residences', counts: summary.residences),
          _RecordCountsRow(label: 'Wishlist', counts: summary.wishlistEntries),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.value,
    required this.label,
    required this.color,
  });

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$value',
          style: theme.textTheme.headlineMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _RecordCountsHeader extends StatelessWidget {
  const _RecordCountsHeader({required this.completed});

  final bool completed;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall;

    return Row(
      children: [
        Expanded(flex: 4, child: Text('Travel history', style: style)),
        Expanded(
          flex: 2,
          child: Text(
            completed ? 'Added' : 'New',
            textAlign: TextAlign.end,
            style: style,
          ),
        ),
        Expanded(
          flex: 2,
          child: Text('Kept', textAlign: TextAlign.end, style: style),
        ),
        Expanded(
          flex: 2,
          child: Text('Conflicts', textAlign: TextAlign.end, style: style),
        ),
      ],
    );
  }
}

class _RecordCountsRow extends StatelessWidget {
  const _RecordCountsRow({required this.label, required this.counts});

  final String label;
  final PersonalImportRecordCounts counts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text(label)),
          Expanded(
            flex: 2,
            child: Text('${counts.newCount}', textAlign: TextAlign.end),
          ),
          Expanded(
            flex: 2,
            child: Text('${counts.unchangedCount}', textAlign: TextAlign.end),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${counts.conflictCount}',
              textAlign: TextAlign.end,
              style: counts.conflictCount > 0
                  ? theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}
