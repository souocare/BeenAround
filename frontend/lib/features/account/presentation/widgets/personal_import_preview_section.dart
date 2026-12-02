import 'package:flutter/material.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../domain/personal_import_preview.dart';
import 'personal_import_summary_card.dart';

class PersonalImportPreviewSection extends StatelessWidget {
  const PersonalImportPreviewSection({required this.preview, super.key});

  final PersonalImportPreview preview;

  static const int _maximumVisibleIssues = 10;

  @override
  Widget build(BuildContext context) {
    final summary = preview.summary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PreviewStatus(preview: preview),

        if (summary != null) ...[
          const SizedBox(height: AppSpacing.lg),
          PersonalImportSummaryCard(summary: summary),
        ],

        const SizedBox(height: AppSpacing.lg),

        _PreferencesSummary(preview: preview),

        if (preview.catalogIssues.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          _IssueSection(
            title: 'Unresolved catalog references',
            description:
                'Some destinations, airports or airlines could not '
                'be matched to this server’s catalog.',
            total: preview.catalogIssues.length,
            isError: true,
            messages: preview.catalogIssues
                .take(_maximumVisibleIssues)
                .map(_catalogIssueMessage)
                .toList(),
          ),
        ],

        if (preview.conflicts.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          _IssueSection(
            title: 'Import conflicts',
            description:
                'These records conflict with your existing data. '
                'Nothing will be imported until the conflicts '
                'are resolved.',
            total: preview.conflicts.length,
            isError: true,
            messages: preview.conflicts
                .take(_maximumVisibleIssues)
                .map(_conflictMessage)
                .toList(),
          ),
        ],

        if (preview.warnings.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          _IssueSection(
            title: 'Warnings',
            description:
                'Review these conditions before confirming '
                'your import.',
            total: preview.warnings.length,
            isError: false,
            messages: preview.warnings
                .take(_maximumVisibleIssues)
                .map(_warningMessage)
                .toList(),
          ),
        ],
      ],
    );
  }

  String _catalogIssueMessage(PersonalImportCatalogIssue issue) {
    final kind = switch (issue.kind) {
      PersonalImportCatalogKind.country => 'Country',
      PersonalImportCatalogKind.city => 'City',
      PersonalImportCatalogKind.airport => 'Airport',
      PersonalImportCatalogKind.airline => 'Airline',
    };

    final reason = switch (issue.code) {
      PersonalImportCatalogIssueCode.notFound =>
        'Not found in the local catalog',
      PersonalImportCatalogIssueCode.identityMismatch =>
        'Catalog identity does not match',
      PersonalImportCatalogIssueCode.ambiguous =>
        'Multiple possible catalog matches',
      PersonalImportCatalogIssueCode.insufficientIdentity =>
        'Insufficient information to identify the reference',
    };

    return '$kind (${issue.sourceId}): $reason.';
  }

  String _conflictMessage(PersonalImportConflict conflict) {
    final kind = switch (conflict.kind) {
      PersonalImportRecordKind.countryVisit => 'Country visit',
      PersonalImportRecordKind.cityVisit => 'City visit',
      PersonalImportRecordKind.flight => 'Flight',
      PersonalImportRecordKind.trip => 'Trip',
      PersonalImportRecordKind.residence => 'Residence',
      PersonalImportRecordKind.wishlistEntry => 'Wishlist entry',
    };

    final reason = switch (conflict.code) {
      PersonalImportConflictCode.recordContentMismatch =>
        'An existing record has different content',
      PersonalImportConflictCode.wishlistDestinationMismatch =>
        'An existing wishlist destination has different content',
      PersonalImportConflictCode.residenceOverlap =>
        'Overlaps an independent residence in your history',
    };

    return '$kind: $reason.\nRecord ID: ${conflict.sourceId}';
  }

  String _warningMessage(PersonalImportWarning warning) {
    return switch (warning.code) {
      PersonalImportWarningCode.sourceResidenceOverlap =>
        'The document contains overlapping residences.\n'
            'Record ID: ${warning.sourceId}',
    };
  }
}

class _PreviewStatus extends StatelessWidget {
  const _PreviewStatus({required this.preview});

  final PersonalImportPreview preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final String title;
    final String message;
    final IconData icon;
    final Color color;

    if (!preview.canImport) {
      title = 'Import blocked';
      message = 'Resolve the issues below before importing this document.';
      icon = Icons.error_outline;
      color = colors.error;
    } else if (!preview.hasChanges) {
      title = 'Already up to date';
      message = 'This document does not contain any new changes to import.';
      icon = Icons.check_circle_outline;
      color = colors.primary;
    } else {
      title = 'Ready to import';
      message = 'Review the proposed changes before confirming your import.';
      icon = Icons.check_circle_outline;
      color = colors.primary;
    }

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(message),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreferencesSummary extends StatelessWidget {
  const _PreferencesSummary({required this.preview});

  final PersonalImportPreview preview;

  @override
  Widget build(BuildContext context) {
    final summary = preview.summary;

    final String message;

    if (!preview.includePreferences) {
      message = 'Your existing preferences will be preserved.';
    } else if (summary == null) {
      message = 'Preference changes could not be analyzed.';
    } else if (!summary.preferencesChanged &&
        summary.continentOverridesChanged == 0) {
      message = 'Your preferences are already up to date.';
    } else {
      message = [
        if (summary.preferencesChanged)
          'Application preferences will be updated.',
        if (summary.continentOverridesChanged > 0)
          '${summary.continentOverridesChanged} continent '
              'assignments will be updated.',
      ].join('\n');
    }

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.tune),
      title: const Text('Preferences'),
      subtitle: Text(message),
    );
  }
}

class _IssueSection extends StatelessWidget {
  const _IssueSection({
    required this.title,
    required this.description,
    required this.total,
    required this.isError,
    required this.messages,
  });

  final String title;
  final String description;
  final int total;
  final bool isError;
  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final color = isError ? colors.error : colors.tertiary;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isError ? Icons.error_outline : Icons.warning_amber_outlined,
                color: color,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '$title ($total)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(description),
          const SizedBox(height: AppSpacing.md),
          for (final message in messages)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: SelectableText(message, style: theme.textTheme.bodySmall),
            ),
          if (total > messages.length)
            Text(
              '${total - messages.length} additional issues '
              'are not shown.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
