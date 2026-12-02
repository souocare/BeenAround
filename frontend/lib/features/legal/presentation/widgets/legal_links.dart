import 'package:flutter/material.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../domain/legal_document.dart';
import '../navigation/open_legal_document.dart';

/// Provides access to legal documents before authentication.
class LegalLinks extends StatelessWidget {
  const LegalLinks({this.enabled = true, super.key});

  final bool enabled;

  void _openDocument(BuildContext context, LegalDocument document) {
    FocusScope.of(context).unfocus();

    openLegalDocument(context, document);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final style = TextButton.styleFrom(
      textStyle: theme.textTheme.bodySmall,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
    );

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton(
          key: const Key('legal_privacy_policy'),
          style: style,
          onPressed: enabled
              ? () => _openDocument(context, LegalDocument.privacyPolicy)
              : null,
          child: const Text('Privacy Policy'),
        ),
        TextButton(
          key: const Key('legal_terms_of_use'),
          style: style,
          onPressed: enabled
              ? () => _openDocument(context, LegalDocument.termsOfUse)
              : null,
          child: const Text('Terms of Use'),
        ),
      ],
    );
  }
}
