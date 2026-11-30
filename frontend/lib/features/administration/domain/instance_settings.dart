/// Persistent configuration of a BeenAround installation.
///
/// Represents a server-confirmed snapshot rather than editable form state.
class InstanceSettings {
  const InstanceSettings({
    required this.instanceName,
    required this.instanceDescription,
    required this.allowPublicRegistration,
    required this.createdAt,
    required this.updatedAt,
  });

  final String instanceName;

  /// Optional public description of the installation.
  final String? instanceDescription;

  /// Persisted registration policy.
  ///
  /// Effective public registration also requires completed initial setup.
  final bool allowPublicRegistration;

  /// UTC timestamp of the initial configuration creation.
  final DateTime createdAt;

  /// UTC timestamp of the last persisted configuration update.
  final DateTime updatedAt;

  factory InstanceSettings.fromJson(Map<String, dynamic> json) {
    return InstanceSettings(
      instanceName: _readRequired<String>(json, 'instance_name'),
      instanceDescription: _readNullable<String>(json, 'instance_description'),
      allowPublicRegistration: _readRequired<bool>(
        json,
        'allow_public_registration',
      ),
      createdAt: _readDateTime(json, 'created_at'),
      updatedAt: _readDateTime(json, 'updated_at'),
    );
  }
}

Object? _readField(Map<String, dynamic> json, String key) {
  if (!json.containsKey(key)) {
    throw FormatException('Missing instance settings field: $key.');
  }

  return json[key];
}

T _readRequired<T>(Map<String, dynamic> json, String key) {
  final value = _readField(json, key);

  if (value is! T) {
    throw FormatException('Invalid instance settings field: $key.');
  }

  return value;
}

T? _readNullable<T>(Map<String, dynamic> json, String key) {
  final value = _readField(json, key);

  if (value == null) {
    return null;
  }

  if (value is! T) {
    throw FormatException('Invalid instance settings field: $key.');
  }

  return value as T;
}

DateTime _readDateTime(Map<String, dynamic> json, String key) {
  final value = _readRequired<String>(json, key);
  final parsed = DateTime.tryParse(value);

  if (parsed == null || !parsed.isUtc) {
    throw FormatException('Invalid instance settings timestamp: $key.');
  }

  return parsed;
}
