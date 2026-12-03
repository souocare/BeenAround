import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../domain/legal_document.dart';
import '../navigation/open_legal_document.dart';

/// Provides access to project licensing, dataset attributions
/// and third-party software licenses.
class LicensesAndAttributionsPage extends StatelessWidget {
  const LicensesAndAttributionsPage({super.key});

  static final _projectLicenseUri = Uri.parse(
    'https://github.com/souocare/BeenAround/blob/HEAD/LICENSE',
  );

  Future<void> _openProjectLicense(BuildContext context) async {
    try {
      final opened = await launchUrl(
        _projectLicenseUri,
        mode: LaunchMode.externalApplication,
      );

      if (opened) {
        return;
      }
    } catch (_) {
      // The external application may be unavailable.
    }

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Unable to open the project license.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Licenses & Attributions')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Open source and open data',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'BeenAround is licensed under the MIT License '
                    'and uses open-source software and geographic '
                    'and aviation datasets.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.gavel_outlined),
                          title: const Text('BeenAround License'),
                          subtitle: const Text('MIT License · View on GitHub'),
                          trailing: const Icon(Icons.open_in_new, size: 20),
                          onTap: () => _openProjectLicense(context),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.public_outlined),
                          title: const Text('Data Sources & Attributions'),
                          subtitle: const Text(
                            'Geographic and aviation datasets.',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => openLegalDocument(
                            context,
                            LegalDocument.dataAttributions,
                          ),
                        ),

                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.font_download_outlined),
                          title: const Text('Manrope Font'),
                          subtitle: const Text('SIL Open Font License 1.1'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => openLegalDocument(
                            context,
                            LegalDocument.manropeLicense,
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.code_outlined),
                          title: const Text('Open Source Licenses'),
                          subtitle: const Text(
                            'Third-party software licenses and notices.',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => showLicensePage(
                            context: context,
                            applicationName: 'BeenAround',
                            applicationLegalese:
                                'Copyright © 2026 BeenAround Contributors',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
