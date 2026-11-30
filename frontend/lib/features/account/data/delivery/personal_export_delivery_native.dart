import 'dart:io';
import 'dart:ui';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/personal_export_delivery.dart';
import '../../domain/personal_export_file.dart';
import '../../domain/personal_export_repository.dart';

PersonalExportDelivery createPersonalExportDelivery({
  required Rect Function() sharePositionOrigin,
}) {
  return NativePersonalExportDelivery(sharePositionOrigin: sharePositionOrigin);
}

class NativePersonalExportDelivery implements PersonalExportDelivery {
  NativePersonalExportDelivery({required Rect Function() sharePositionOrigin})
    : this._(sharePositionOrigin);

  NativePersonalExportDelivery._(this._sharePositionOrigin);

  final Rect Function() _sharePositionOrigin;

  @override
  Future<PersonalExportDeliveryResult> deliver(
    PersonalExportFile file, {
    required bool Function() isSessionCurrent,
  }) async {
    Directory? exportDirectory;

    try {
      if (!isSessionCurrent()) {
        return PersonalExportDeliveryResult.dismissed;
      }

      final temporaryDirectory = await getTemporaryDirectory();

      if (!isSessionCurrent()) {
        return PersonalExportDeliveryResult.dismissed;
      }

      exportDirectory = await temporaryDirectory.createTemp(
        'beenaround-export-',
      );

      if (!isSessionCurrent()) {
        return PersonalExportDeliveryResult.dismissed;
      }

      final exportFile = File(path.join(exportDirectory.path, file.filename));

      await exportFile.writeAsBytes(file.bytes, flush: true);

      if (!isSessionCurrent()) {
        return PersonalExportDeliveryResult.dismissed;
      }

      final sharePositionOrigin = _sharePositionOrigin();

      if (!isSessionCurrent()) {
        return PersonalExportDeliveryResult.dismissed;
      }

      final result = await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(exportFile.path, mimeType: PersonalExportFile.mimeType),
          ],
          sharePositionOrigin: sharePositionOrigin,
        ),
      );

      switch (result.status) {
        case ShareResultStatus.success:
          return PersonalExportDeliveryResult.completed;

        case ShareResultStatus.dismissed:
          return PersonalExportDeliveryResult.dismissed;

        case ShareResultStatus.unavailable:
          return PersonalExportDeliveryResult.completed;
      }
    } catch (_) {
      throw const PersonalExportException(PersonalExportFailure.deliveryFailed);
    } finally {
      if (exportDirectory != null) {
        try {
          await exportDirectory.delete(recursive: true);
        } catch (_) {
          // Temporary file cleanup is best effort.
        }
      }
    }
  }
}
