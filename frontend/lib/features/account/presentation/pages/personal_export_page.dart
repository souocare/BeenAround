import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../application/personal_export_cubit.dart';
import '../../application/personal_export_state.dart';
import '../../domain/personal_export_repository.dart';

class PersonalExportPage extends StatelessWidget {
  const PersonalExportPage({super.key});

  static const _maximumContentWidth = 560.0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Export My Data')),
      body: SafeArea(
        child: BlocBuilder<PersonalExportCubit, PersonalExportState>(
          builder: (context, state) {
            if (state.isInvalidated) {
              return const SizedBox.shrink();
            }

            return Align(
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _ExportIntroduction(),

                      const SizedBox(height: AppSpacing.xxl),

                      const _ExportContents(),

                      const SizedBox(height: AppSpacing.xl),

                      const _ExportFormat(),

                      const SizedBox(height: AppSpacing.xl),

                      const _ExportPrivacyNotice(),

                      const SizedBox(height: AppSpacing.xl),

                      if (state.hasFailure) ...[
                        _ExportFeedback(
                          icon: Icons.error_outline,
                          message: _failureMessage(state.failure),
                          isError: true,
                        ),

                        const SizedBox(height: AppSpacing.lg),
                      ],

                      if (state.isCompleted) ...[
                        const _ExportFeedback(
                          icon: Icons.check_circle_outline,
                          message: kIsWeb
                              ? 'Your download has been started.'
                              : 'Your export has been prepared and shared '
                                    'with the system.',
                        ),

                        const SizedBox(height: AppSpacing.lg),
                      ],

                      _ExportButton(state: state),

                      const SizedBox(height: AppSpacing.md),

                      const _ExportDeliveryHint(),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  String _failureMessage(PersonalExportFailure? failure) {
    return switch (failure) {
      PersonalExportFailure.unauthorized =>
        'Your session is no longer authorized.',

      PersonalExportFailure.unavailable =>
        'Unable to connect to the server. Please try again.',

      PersonalExportFailure.invalidResponse =>
        'The server returned an invalid export. '
            'Please try again.',

      PersonalExportFailure.deliveryFailed =>
        'Your export could not be opened or downloaded. '
            'Please try again.',

      PersonalExportFailure.unexpected || null =>
        'Your personal data could not be exported. '
            'Please try again.',
    };
  }
}

class _ExportIntroduction extends StatelessWidget {
  const _ExportIntroduction();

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
          child: Icon(Icons.download_outlined, size: 38, color: colors.primary),
        ),

        const SizedBox(height: AppSpacing.xl),

        Semantics(
          header: true,
          child: Text(
            'Your travels, your data.',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.sm),

        Text(
          'Download a portable copy of your personal '
          'BeenAround travel history and preferences.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ExportContents extends StatelessWidget {
  const _ExportContents();

  @override
  Widget build(BuildContext context) {
    return const _ExportSection(
      title: 'Included in your export',
      children: [
        _ExportItem(
          icon: Icons.public,
          title: 'Country and city visits',
          subtitle: 'Visit history, dates and date precision.',
        ),

        _ExportItem(
          icon: Icons.flight_outlined,
          title: 'Flights',
          subtitle: 'Routes, airports and aviation details.',
        ),

        _ExportItem(
          icon: Icons.luggage_outlined,
          title: 'Trips',
          subtitle: 'Journeys and their associated records.',
        ),

        _ExportItem(
          icon: Icons.home_outlined,
          title: 'Residence history',
          subtitle: 'Places where you have lived.',
        ),

        _ExportItem(
          icon: Icons.favorite_border,
          title: 'Wishlist',
          subtitle: 'Destinations you would like to visit.',
        ),

        _ExportItem(
          icon: Icons.tune,
          title: 'Personal preferences',
          subtitle: 'Application and geographical preferences.',
        ),
      ],
    );
  }
}

class _ExportFormat extends StatelessWidget {
  const _ExportFormat();

  @override
  Widget build(BuildContext context) {
    return const _ExportSection(
      title: 'File format',
      footer:
          'The versioned JSON format is designed for data '
          'portability and can be imported into BeenAround.',
      children: [
        _ExportItem(
          icon: Icons.data_object,
          title: 'JSON',
          subtitle: 'Portable, structured data',
          trailing: '.json',
        ),
      ],
    );
  }
}

class _ExportSection extends StatelessWidget {
  const _ExportSection({
    required this.title,
    required this.children,
    this.footer,
  });

  final String title;
  final List<Widget> children;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.sm,
            bottom: AppSpacing.sm,
          ),
          child: Semantics(
            header: true,
            child: Text(
              title.toUpperCase(),
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),

        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: colors.outline.withValues(alpha: 0.5)),
          ),
          child: Column(
            children: [
              for (var index = 0; index < children.length; index++) ...[
                if (index > 0)
                  const Divider(
                    height: 1,
                    indent: 56,
                    endIndent: AppSpacing.lg,
                  ),

                children[index],
              ],
            ],
          ),
        ),

        if (footer != null)
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.sm,
              right: AppSpacing.sm,
              top: AppSpacing.sm,
            ),
            child: Text(
              footer!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _ExportItem extends StatelessWidget {
  const _ExportItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: colors.onSurfaceVariant),

          const SizedBox(width: AppSpacing.lg),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),

                const SizedBox(height: AppSpacing.xs),

                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.sm),

            Text(
              trailing!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExportPrivacyNotice extends StatelessWidget {
  const _ExportPrivacyNotice();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.tertiary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.tertiary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: colors.tertiary, size: 22),

          const SizedBox(width: AppSpacing.md),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keep your export safe',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.tertiary,
                  ),
                ),

                const SizedBox(height: AppSpacing.sm),

                Text(
                  'This file contains personal travel and location '
                  'information and is not encrypted. Store it securely '
                  'and only share it with people you trust.',
                  style: theme.textTheme.bodyMedium,
                ),

                const SizedBox(height: AppSpacing.sm),

                Text(
                  'Passwords, authentication tokens and account '
                  'credentials are not included.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExportFeedback extends StatelessWidget {
  const _ExportFeedback({
    required this.icon,
    required this.message,
    this.isError = false,
  });

  final IconData icon;
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final foreground = isError ? colors.error : colors.onSurface;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: isError
              ? colors.error.withValues(alpha: 0.08)
              : colors.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: isError
                ? colors.error.withValues(alpha: 0.25)
                : colors.outline.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: foreground, size: 22),

            const SizedBox(width: AppSpacing.md),

            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExportButton extends StatelessWidget {
  const _ExportButton({required this.state});

  final PersonalExportState state;

  @override
  Widget build(BuildContext context) {
    final label = switch (state.phase) {
      PersonalExportPhase.downloading => 'Preparing export…',
      PersonalExportPhase.delivering => 'Opening export…',
      PersonalExportPhase.failure => 'Try Again',
      _ => 'Export JSON',
    };

    return FilledButton.icon(
      key: const Key('personal-export-button'),
      onPressed: state.canExport
          ? () {
              context.read<PersonalExportCubit>().exportPersonalData();
            }
          : null,
      icon: state.isBusy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                semanticsLabel: 'Preparing personal export',
              ),
            )
          : const Icon(Icons.download_outlined),
      label: Text(label),
    );
  }
}

class _ExportDeliveryHint extends StatelessWidget {
  const _ExportDeliveryHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Text(
      kIsWeb
          ? 'Your browser will download the generated JSON file.'
          : 'Choose where to save or share your JSON file '
                'using your device’s sharing options.',
      textAlign: TextAlign.center,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
