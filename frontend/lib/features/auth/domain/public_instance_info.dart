/// Public information about the configured BeenAround instance.
///
/// Available before authentication.
///
/// Registration availability represents the effective server policy,
/// rather than the underlying administrative configuration.
///
/// Version metadata may be unavailable on older servers.
class PublicInstanceInfo {
  const PublicInstanceInfo({
    required this.instanceName,
    required this.instanceDescription,
    required this.registrationEnabled,
    this.serverVersion,
    this.apiVersion,
  });

  final String instanceName;
  final String? instanceDescription;
  final bool registrationEnabled;
  final String? serverVersion;
  final String? apiVersion;

  factory PublicInstanceInfo.fromJson(Map<String, dynamic> json) {
    final instanceName = json['instance_name'];
    final instanceDescription = json['instance_description'];
    final registrationEnabled = json['registration_enabled'];

    if (instanceName is! String || instanceName.trim().isEmpty) {
      throw const FormatException('Invalid instance name.');
    }

    if (!json.containsKey('instance_description') ||
        (instanceDescription != null && instanceDescription is! String)) {
      throw const FormatException('Invalid instance description.');
    }

    if (registrationEnabled is! bool) {
      throw const FormatException('Invalid registration availability.');
    }

    return PublicInstanceInfo(
      instanceName: instanceName,
      instanceDescription: instanceDescription as String?,
      registrationEnabled: registrationEnabled,
      serverVersion: _parseOptionalVersion(
        json['server_version'],
        'server version',
      ),
      apiVersion: _parseOptionalVersion(json['api_version'], 'API version'),
    );
  }

  static String? _parseOptionalVersion(Object? value, String field) {
    if (value == null) {
      return null;
    }

    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Invalid $field.');
    }

    return value;
  }
}
