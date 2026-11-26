/// A configurable country and its effective continent assignment.
class ContinentAssignment {
  const ContinentAssignment({
    required this.countryCode,
    required this.countryName,
    required this.defaultContinent,
    required this.effectiveContinent,
    required this.allowedContinents,
    required this.isOverridden,
  });

  final String countryCode;
  final String countryName;
  final String defaultContinent;
  final String effectiveContinent;
  final List<String> allowedContinents;
  final bool isOverridden;

  factory ContinentAssignment.fromJson(Map<String, dynamic> json) {
    final allowed = json['allowed_continents'];

    if (allowed is! List || allowed.any((value) => value is! String)) {
      throw const FormatException('Invalid allowed continents.');
    }

    final countryCode = _requiredString(json, 'country_code');
    final countryName = _requiredString(json, 'country_name');
    final defaultContinent = _requiredString(json, 'default_continent');
    final effectiveContinent = _requiredString(json, 'effective_continent');

    final allowedContinents = List<String>.unmodifiable(allowed.cast<String>());

    if (allowedContinents.isEmpty ||
        !allowedContinents.contains(defaultContinent) ||
        !allowedContinents.contains(effectiveContinent)) {
      throw const FormatException('Invalid continent assignment.');
    }

    final isOverridden = json['is_overridden'];

    if (isOverridden is! bool ||
        isOverridden != (effectiveContinent != defaultContinent)) {
      throw const FormatException('Invalid continent override state.');
    }

    return ContinentAssignment(
      countryCode: countryCode,
      countryName: countryName,
      defaultContinent: defaultContinent,
      effectiveContinent: effectiveContinent,
      allowedContinents: allowedContinents,
      isOverridden: isOverridden,
    );
  }

  static String _requiredString(Map<String, dynamic> json, String key) {
    final value = json[key];

    if (value is! String || value.isEmpty) {
      throw FormatException('Invalid or missing field: $key.');
    }

    return value;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    if (other is! ContinentAssignment) return false;

    if (countryCode != other.countryCode ||
        countryName != other.countryName ||
        defaultContinent != other.defaultContinent ||
        effectiveContinent != other.effectiveContinent ||
        isOverridden != other.isOverridden ||
        allowedContinents.length != other.allowedContinents.length) {
      return false;
    }

    for (var index = 0; index < allowedContinents.length; index++) {
      if (allowedContinents[index] != other.allowedContinents[index]) {
        return false;
      }
    }

    return true;
  }

  @override
  int get hashCode => Object.hash(
    countryCode,
    countryName,
    defaultContinent,
    effectiveContinent,
    isOverridden,
    Object.hashAll(allowedContinents),
  );
}
