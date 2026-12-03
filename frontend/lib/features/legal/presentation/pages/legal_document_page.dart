import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../domain/legal_document.dart';

/// Displays a legal document bundled with the application.
///
/// Documents are loaded locally and remain available without a server
/// connection. External links are opened only when explicitly selected.
class LegalDocumentPage extends StatefulWidget {
  const LegalDocumentPage({required this.document, super.key});

  final LegalDocument document;

  @override
  State<LegalDocumentPage> createState() => _LegalDocumentPageState();
}

class _LegalDocumentPageState extends State<LegalDocumentPage> {
  late Future<String> _documentFuture;

  @override
  void initState() {
    super.initState();

    _documentFuture = _loadDocument();
  }

  @override
  void didUpdateWidget(covariant LegalDocumentPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.document != widget.document) {
      _documentFuture = _loadDocument();
    }
  }

  Future<String> _loadDocument() {
    return rootBundle.loadString(widget.document.assetPath);
  }

  void _retry() {
    setState(() {
      _documentFuture = _loadDocument();
    });
  }

  Future<void> _openLink(String? href) async {
    if (href == null) {
      return;
    }

    final uri = Uri.tryParse(href);

    if (uri == null) {
      return;
    }

    final isWebLink =
        (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty;

    final isEmailLink = uri.scheme == 'mailto' && uri.path.isNotEmpty;

    if (!isWebLink && !isEmailLink) {
      return;
    }

    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!opened && mounted) {
        _showLinkFailure();
      }
    } catch (_) {
      if (mounted) {
        _showLinkFailure();
      }
    }
  }

  void _showLinkFailure() {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Unable to open this link.')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(widget.document.title)),
      body: SafeArea(
        top: false,
        child: FutureBuilder<String>(
          future: _documentFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError || !snapshot.hasData) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.description_outlined,
                        size: 40,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      const Text(
                        'Unable to load this document.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextButton(
                        onPressed: _retry,
                        child: const Text('Try Again'),
                      ),
                    ],
                  ),
                ),
              );
            }

            return SelectionArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xl,
                  vertical: AppSpacing.xxl,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: SizedBox(
                      width: double.infinity,
                      child: widget.document.isMarkdown
                          ? MarkdownBody(
                              data: snapshot.data!,
                              selectable: false,
                              onTapLink: (_, href, _) {
                                _openLink(href);
                              },
                              styleSheet: MarkdownStyleSheet.fromTheme(theme)
                                  .copyWith(
                                    p: theme.textTheme.bodyMedium?.copyWith(
                                      height: 1.65,
                                    ),
                                    h1: theme.textTheme.headlineMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                    h2: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                    h3: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                    a: theme.textTheme.bodyMedium?.copyWith(
                                      color: colors.primary,
                                      decoration: TextDecoration.underline,
                                    ),
                                    blockSpacing: AppSpacing.lg,
                                    listIndent: AppSpacing.xl,
                                  ),
                            )
                          : Text(
                              snapshot.data!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                height: 1.65,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
