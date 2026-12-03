import 'package:flutter/foundation.dart';

class ServerConfig {
  const ServerConfig._(this.baseUrl);

  static const String _webApiUrl = String.fromEnvironment('BEENAROUND_API_URL');

  final Uri baseUrl;

  bool get isSecure => baseUrl.scheme == 'https';

  static ServerConfig? parse(String input) {
    final value = input.trim();

    if (value.isEmpty) {
      return null;
    }

    final uri = Uri.tryParse(value);

    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }

    // The server URL represents an origin, not an API endpoint.
    if (uri.path.isNotEmpty && uri.path != '/') {
      return null;
    }

    return ServerConfig._(uri.replace(path: '', query: null, fragment: null));
  }

  Uri get apiBaseUrl => baseUrl.replace(path: '/api/v1/');

  static ServerConfig? forWeb() {
    if (!kIsWeb) {
      return null;
    }

    if (kDebugMode && _webApiUrl.isNotEmpty) {
      return ServerConfig.parse(_webApiUrl);
    }

    return ServerConfig.parse(Uri.base.origin);
  }
}
