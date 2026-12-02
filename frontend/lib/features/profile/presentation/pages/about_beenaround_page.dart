import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_tokens.dart';

/// Displays application metadata and project information.
class AboutBeenAroundPage extends StatefulWidget {
  const AboutBeenAroundPage({super.key});

  @override
  State<AboutBeenAroundPage> createState() => _AboutBeenAroundPageState();
}

class _AboutBeenAroundPageState extends State<AboutBeenAroundPage> {
  static final _sourceCodeUri = Uri.parse(
    'https://github.com/souocare/BeenAround',
  );

  static final _issuesUri = Uri.parse(
    'https://github.com/souocare/BeenAround/issues',
  );

  static final _contactUri = Uri(
    scheme: 'mailto',
    path: 'gcare.fonseca99@outlook.com',
  );

  late final Future<PackageInfo> _packageInfo;

  @override
  void initState() {
    super.initState();
    _packageInfo = PackageInfo.fromPlatform();
  }

  Future<void> _openLink(Uri uri) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (opened) {
        return;
      }
    } catch (_) {
      // The external application may be unavailable.
    }

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Unable to open the link.')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('About BeenAround')),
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
                  const SizedBox(height: AppSpacing.xl),

                  // Application identity
                  Center(
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Icon(
                        Icons.public_rounded,
                        size: 52,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),

                  const SizedBox(height: AppSpacing.xl),

                  Text(
                    'BeenAround',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: AppSpacing.sm),

                  Text(
                    'Your world, your journeys, your memories.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),

                  const SizedBox(height: AppSpacing.xl),

                  Text(
                    'An open-source, self-hosted application for '
                    'recording, organizing, and exploring your '
                    'personal travel history.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: AppSpacing.xxl),

                  // Application information
                  Text('Application', style: theme.textTheme.titleMedium),

                  const SizedBox(height: AppSpacing.md),

                  FutureBuilder<PackageInfo>(
                    future: _packageInfo,
                    builder: (context, snapshot) {
                      final info = snapshot.data;

                      final fallback =
                          snapshot.connectionState == ConnectionState.done
                          ? 'Unavailable'
                          : 'Loading…';

                      return Card(
                        clipBehavior: Clip.antiAlias,
                        margin: EdgeInsets.zero,
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.info_outline),
                              title: const Text('App Version'),
                              subtitle: Text(info?.version ?? fallback),
                            ),
                            const Divider(height: 1),
                            ListTile(
                              leading: const Icon(Icons.numbers_outlined),
                              title: const Text('Build Number'),
                              subtitle: Text(info?.buildNumber ?? fallback),
                            ),
                            const Divider(height: 1),
                            const ListTile(
                              leading: Icon(Icons.gavel_outlined),
                              title: Text('License'),
                              subtitle: Text('MIT License'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: AppSpacing.xxl),

                  // Project resources
                  Text('Project', style: theme.textTheme.titleMedium),

                  const SizedBox(height: AppSpacing.md),

                  Card(
                    clipBehavior: Clip.antiAlias,
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.code_outlined),
                          title: const Text('Source Code'),
                          subtitle: const Text('Explore BeenAround on GitHub.'),
                          trailing: const Icon(Icons.open_in_new, size: 20),
                          onTap: () => _openLink(_sourceCodeUri),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.bug_report_outlined),
                          title: const Text('Report an Issue'),
                          subtitle: const Text(
                            'Report bugs or suggest improvements.',
                          ),
                          trailing: const Icon(Icons.open_in_new, size: 20),
                          onTap: () => _openLink(_issuesUri),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.mail_outline),
                          title: const Text('Contact'),
                          subtitle: const Text(
                            'Contact the project maintainer.',
                          ),
                          trailing: const Icon(Icons.open_in_new, size: 20),
                          onTap: () => _openLink(_contactUri),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: AppSpacing.xxl),

                  Text(
                    'Copyright © 2026 BeenAround Contributors',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),

                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
