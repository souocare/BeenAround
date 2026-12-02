import 'dart:typed_data';

/// A native BeenAround export document selected for import.
///
/// The original bytes must be preserved between preview and confirmation.
final class PersonalImportFile {
  PersonalImportFile({required Uint8List bytes, required this.filename})
    : bytes = Uint8List.fromList(bytes).asUnmodifiableView();

  static const String mimeType = 'application/json';

  static const int maxSizeBytes = 20 * 1024 * 1024;

  final Uint8List bytes;
  final String filename;

  int get sizeBytes => bytes.lengthInBytes;
}
