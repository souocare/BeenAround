import 'dart:async';
import 'dart:js_interop';
import 'dart:ui';

import 'package:web/web.dart' as web;

import '../../domain/personal_export_delivery.dart';
import '../../domain/personal_export_file.dart';
import '../../domain/personal_export_repository.dart';

PersonalExportDelivery createPersonalExportDelivery({
  required Rect Function() sharePositionOrigin,
}) {
  return const WebPersonalExportDelivery();
}

class WebPersonalExportDelivery implements PersonalExportDelivery {
  const WebPersonalExportDelivery();

  @override
  Future<PersonalExportDeliveryResult> deliver(
    PersonalExportFile file, {
    required bool Function() isSessionCurrent,
  }) async {
    if (!isSessionCurrent()) {
      return PersonalExportDeliveryResult.dismissed;
    }

    String? objectUrl;
    web.HTMLAnchorElement? anchor;
    var downloadStarted = false;

    try {
      final blob = web.Blob(
        <JSAny>[file.bytes.toJS].toJS,
        web.BlobPropertyBag(type: PersonalExportFile.mimeType),
      );

      final url = web.URL.createObjectURL(blob);
      objectUrl = url;

      final body = web.document.body;

      if (body == null) {
        throw const PersonalExportException(
          PersonalExportFailure.deliveryFailed,
        );
      }

      anchor = web.HTMLAnchorElement()
        ..href = url
        ..download = file.filename
        ..style.display = 'none';

      body.appendChild(anchor);

      if (!isSessionCurrent()) {
        return PersonalExportDeliveryResult.dismissed;
      }

      anchor.click();
      downloadStarted = true;

      return PersonalExportDeliveryResult.completed;
    } on PersonalExportException {
      rethrow;
    } catch (_) {
      throw const PersonalExportException(PersonalExportFailure.deliveryFailed);
    } finally {
      anchor?.remove();

      final url = objectUrl;

      if (url != null) {
        if (downloadStarted) {
          Timer(
            const Duration(seconds: 30),
            () => web.URL.revokeObjectURL(url),
          );
        } else {
          web.URL.revokeObjectURL(url);
        }
      }
    }
  }
}
