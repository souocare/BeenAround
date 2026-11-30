import 'package:flutter/material.dart';

/// Displays the public identity of a BeenAround installation.
class AuthInstanceHeader extends StatelessWidget {
  const AuthInstanceHeader({
    this.instanceName = 'BeenAround',
    this.instanceDescription,
    super.key,
  });

  final String instanceName;
  final String? instanceDescription;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final description = instanceDescription;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Icon(Icons.explore_outlined, size: 76, color: colors.primary),
        ),

        const SizedBox(height: 20),

        Text(
          instanceName,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w600,
          ),
        ),

        if (description != null && description.trim().isNotEmpty) ...[
          const SizedBox(height: 8),

          Text(
            description,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }
}
