import 'package:beenaround/core/widgets/beenaround_logo.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../auth/data/public_instance_repository.dart';
import '../../../auth/domain/public_instance_info.dart';

import '../../../../app/theme/app_tokens.dart';

/// Displays application metadata and project information.
class AboutBeenAroundPage extends StatefulWidget {
  const AboutBeenAroundPage({
    required this.publicInstanceRepository,
    super.key,
  });

  final PublicInstanceRepository publicInstanceRepository;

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
  late final Future<PublicInstanceInfo> _serverInfo;

  @override
  void initState() {
    super.initState();

    _packageInfo = PackageInfo.fromPlatform();
    _serverInfo = widget.publicInstanceRepository.getInfo();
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
                  // Application identity
                  const Center(child: BeenAroundLogo(size: 112)),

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

                  Text('Server', style: theme.textTheme.titleMedium),

                  const SizedBox(height: AppSpacing.md),

                  FutureBuilder<PublicInstanceInfo>(
                    future: _serverInfo,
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
                              leading: const Icon(Icons.dns_outlined),
                              title: const Text('Server Version'),
                              subtitle: Text(info?.serverVersion ?? fallback),
                            ),
                            const Divider(height: 1),
                            ListTile(
                              leading: const Icon(Icons.api_outlined),
                              title: const Text('API Version'),
                              subtitle: Text(info?.apiVersion ?? fallback),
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
