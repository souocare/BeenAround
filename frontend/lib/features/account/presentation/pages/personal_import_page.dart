import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../application/personal_import_cubit.dart';
import '../../application/personal_import_state.dart';
import '../../domain/personal_import_failure.dart';
import '../widgets/personal_import_preview_section.dart';
import '../widgets/personal_import_summary_card.dart';

class PersonalImportPage extends StatelessWidget {
  const PersonalImportPage({super.key});

  static const double _maximumContentWidth = 560;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PersonalImportCubit, PersonalImportState>(
      builder: (context, state) {
        if (state.isInvalidated) {
          return const SizedBox.shrink();
        }

        return PopScope(
          canPop: !state.isImporting,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Import My Data'),
              automaticallyImplyLeading: !state.isImporting,
            ),
            body: SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: _maximumContentWidth,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: AppSpacing.xl,
                    ),
                    child: state.isCompleted
                        ? _CompletedImport(state: state)
                        : _ImportWorkflow(state: state),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ImportWorkflow extends StatelessWidget {
  const _ImportWorkflow({required this.state});

  final PersonalImportState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PersonalImportCubit>();
    final preview = state.preview;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _ImportIntroduction(),

        const SizedBox(height: AppSpacing.xxl),

        _FileSelectionCard(state: state),

        const SizedBox(height: AppSpacing.lg),

        _ImportOptions(state: state),

        const SizedBox(height: AppSpacing.lg),

        const _MergeNotice(),

        if (state.hasFailure) ...[
          const SizedBox(height: AppSpacing.lg),
          _ImportFailureNotice(state: state),
        ],

        if (state.isBusy) ...[
          const SizedBox(height: AppSpacing.lg),
          _ImportProgress(state: state),
        ],

        if (state.hasPreview && preview != null) ...[
          const SizedBox(height: AppSpacing.xxl),
          Text('Import preview', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.lg),
          PersonalImportPreviewSection(preview: preview),
        ],

        const SizedBox(height: AppSpacing.xl),

        if (state.hasPreview) ...[
          if (state.isUpToDate)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            )
          else if (state.canConfirm)
            FilledButton.icon(
              key: const Key('personal-import-confirm-button'),
              onPressed: cubit.confirmImport,
              icon: const Icon(Icons.file_upload_outlined),
              label: const Text('Confirm Import'),
            )
          else
            const FilledButton(
              onPressed: null,
              child: Text('Import Unavailable'),
            ),
        ] else
          FilledButton.icon(
            key: const Key('personal-import-analyze-button'),
            onPressed: state.canAnalyze ? cubit.analyzeFile : null,
            icon: const Icon(Icons.fact_check_outlined),
            label: Text(
              state.requiresReanalysis ? 'Analyze Again' : 'Analyze File',
            ),
          ),

        if (state.hasPreview && !state.isUpToDate) ...[
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: state.canAnalyze ? cubit.analyzeFile : null,
            child: const Text('Analyze Again'),
          ),
        ],
      ],
    );
  }
}

class _ImportIntroduction extends StatelessWidget {
  const _ImportIntroduction();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: Icon(
            Icons.upload_file_outlined,
            size: 38,
            color: colors.primary,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Semantics(
          header: true,
          child: Text(
            'Restore your travel history',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Import a BeenAround export file to merge your '
          'travel history with your existing data.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _FileSelectionCard extends StatelessWidget {
  const _FileSelectionCard({required this.state});

  final PersonalImportState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cubit = context.read<PersonalImportCubit>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          state.hasFile ? 'SELECTED FILE' : 'IMPORT FILE',
          style: theme.textTheme.labelMedium?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Material(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                _buildDocumentIcon(context),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tooltip(
                        message: state.filename ?? 'No file selected',
                        child: Text(
                          state.filename ?? 'No file selected',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        state.hasFile
                            ? 'JSON document · '
                                  '${_formatSize(state.fileSizeBytes!)}'
                            : 'BeenAround JSON · Maximum 20 MiB',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.hasFile)
                  IconButton(
                    tooltip: 'Remove selected file',
                    onPressed: state.canSelectFile ? cubit.clearFile : null,
                    icon: const Icon(Icons.cancel_rounded, size: 22),
                    color: colors.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        TextButton(
          key: const Key('personal-import-select-file-button'),
          onPressed: state.canSelectFile ? cubit.selectFile : null,
          child: Text(
            state.hasFile ? 'Change File' : 'Select JSON File',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildDocumentIcon(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SizedBox(
      width: 44,
      height: 54,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.insert_drive_file_rounded,
            size: 52,
            color: colors.onSurfaceVariant.withValues(alpha: 0.8),
          ),
          Positioned(
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'JSON',
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KiB';
    }

    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
  }
}

class _ImportOptions extends StatelessWidget {
  const _ImportOptions({required this.state});

  final PersonalImportState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cubit = context.read<PersonalImportCubit>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'IMPORT OPTIONS',
          style: theme.textTheme.labelMedium?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Material(
          color: colors.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(color: colors.outline.withValues(alpha: 0.5)),
          ),
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile.adaptive(
            key: const Key('personal-import-preferences-switch'),
            value: state.includePreferences,
            onChanged: state.canChangeOptions
                ? cubit.setIncludePreferences
                : null,
            title: const Text('Import preferences'),
            subtitle: const Text(
              'Include appearance, distance units, country '
              'counting and continent assignments.',
            ),
          ),
        ),
      ],
    );
  }
}

class _MergeNotice extends StatelessWidget {
  const _MergeNotice();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.primary.withValues(alpha: 0.20)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: colors.primary),
          const SizedBox(width: AppSpacing.md),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Non-destructive import',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                SizedBox(height: AppSpacing.sm),
                Text(
                  'Your existing travel records will not be '
                  'deleted or overwritten.',
                ),
                SizedBox(height: AppSpacing.sm),
                Text(
                  'Previously imported records are recognized '
                  'by their original identities. Independently '
                  'created visits may be imported as separate records.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportProgress extends StatelessWidget {
  const _ImportProgress({required this.state});

  final PersonalImportState state;

  @override
  Widget build(BuildContext context) {
    final message = switch (state.phase) {
      PersonalImportPhase.selecting => 'Waiting for file selection…',
      PersonalImportPhase.analyzing => 'Analyzing your travel history…',
      PersonalImportPhase.importing =>
        'Importing your travel history. Please keep this page open.',
      _ => 'Please wait…',
    };

    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LinearProgressIndicator(),
          const SizedBox(height: AppSpacing.md),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _ImportFailureNotice extends StatelessWidget {
  const _ImportFailureNotice({required this.state});

  final PersonalImportState state;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: colors.error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: colors.error.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, color: colors.error),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    _failureMessage(state.failure),
                    style: TextStyle(color: colors.error),
                  ),
                ),
              ],
            ),
            if (state.requiresReanalysis) ...[
              const SizedBox(height: AppSpacing.md),
              const Text(
                'Analyze the document again to check the current '
                'server state before confirming another import.',
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _failureMessage(PersonalImportFailure? failure) {
    return switch (failure) {
      PersonalImportFailure.unauthorized =>
        'Your session is no longer authorized.',
      PersonalImportFailure.forbidden =>
        'This import request was not authorized by the server.',
      PersonalImportFailure.unavailable =>
        'Unable to communicate with the server.',
      PersonalImportFailure.invalidDocument =>
        'The selected file is not a valid supported '
            'BeenAround export.',
      PersonalImportFailure.fileTooLarge =>
        'The selected file exceeds the 20 MiB limit.',
      PersonalImportFailure.fileReadFailed =>
        'The selected file could not be read.',
      PersonalImportFailure.unsupportedMediaType =>
        'The server does not support this file format.',
      PersonalImportFailure.invalidResponse =>
        'The server returned an invalid import response.',
      PersonalImportFailure.importBlocked =>
        'The import is blocked by conflicts or unresolved references.',
      PersonalImportFailure.stalePreview =>
        'Your travel data has changed since the last analysis.',
      PersonalImportFailure.unexpected ||
      null => 'The import operation could not be completed.',
    };
  }
}

class _CompletedImport extends StatelessWidget {
  const _CompletedImport({required this.state});

  final PersonalImportState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final result = state.result;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.xxl),
        Icon(Icons.check_circle_outline, size: 76, color: colors.primary),
        const SizedBox(height: AppSpacing.xl),
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            'Import completed',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Your travel history has been successfully merged.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        if (result != null) ...[
          const SizedBox(height: AppSpacing.xxl),
          PersonalImportSummaryCard(summary: result, completed: true),
          if (result.preferencesChanged ||
              result.continentOverridesChanged > 0) ...[
            const SizedBox(height: AppSpacing.lg),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.tune),
              title: Text('Preferences updated'),
            ),
          ],
        ],
        const SizedBox(height: AppSpacing.xl),
        FilledButton(
          key: const Key('personal-import-done-button'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
