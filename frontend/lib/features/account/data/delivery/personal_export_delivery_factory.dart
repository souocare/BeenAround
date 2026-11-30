import 'dart:ui';

import '../../domain/personal_export_delivery.dart';
import 'personal_export_delivery_native.dart'
    if (dart.library.js_interop) 'personal_export_delivery_web.dart'
    as platform;

PersonalExportDelivery createPersonalExportDelivery({
  required Rect Function() sharePositionOrigin,
}) {
  return platform.createPersonalExportDelivery(
    sharePositionOrigin: sharePositionOrigin,
  );
}
