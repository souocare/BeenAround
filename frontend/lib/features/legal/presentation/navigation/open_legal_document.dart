import 'package:flutter/material.dart';

import '../../domain/legal_document.dart';
import '../pages/legal_document_page.dart';

/// Opens a bundled legal document.
Future<void> openLegalDocument(
  BuildContext context,
  LegalDocument document,
) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => LegalDocumentPage(document: document),
    ),
  );
}
