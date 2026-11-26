import 'package:beenaround/features/preferences/presentation/widgets/continent_assignments_section.dart';
import 'package:beenaround/features/preferences/presentation/widgets/country_counting_system_section.dart';
import 'package:flutter/material.dart';

class CountryCountPage extends StatelessWidget {
  const CountryCountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Country Count')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Customize how countries and continents '
                  'are counted in your travel history.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),

                const SizedBox(height: 32),

                Text(
                  'COUNTRY COUNTING SYSTEM',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),

                const SizedBox(height: 12),

                const CountryCountingSystemSection(),

                const SizedBox(height: 32),

                Text(
                  'CONTINENT ASSIGNMENTS',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),

                const SizedBox(height: 12),

                const ContinentAssignmentsSection(),

                const SizedBox(height: 32),

                Text(
                  'Your preferences are saved to your account. '
                  'Their effect on travel statistics and maps '
                  'will be introduced in a future update.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
