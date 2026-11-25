import '../../features/preferences/domain/user_preferences.dart';

/// Formats canonical kilometer distances for display.
class DistanceFormatter {
  const DistanceFormatter._();

  static const double kilometersPerMile = 1.609344;

  /// Formats a distance stored in kilometers using the requested unit.
  ///
  /// Uses English number formatting until additional languages are supported.
  static String format(
    double distanceKm, {
    required DistanceUnit unit,
    int decimalPlaces = 0,
  }) {
    if (!distanceKm.isFinite || distanceKm < 0) {
      throw ArgumentError.value(
        distanceKm,
        'distanceKm',
        'Distance must be finite and non-negative.',
      );
    }

    if (decimalPlaces < 0 || decimalPlaces > 6) {
      throw RangeError.range(decimalPlaces, 0, 6, 'decimalPlaces');
    }

    final converted = switch (unit) {
      DistanceUnit.km => distanceKm,
      DistanceUnit.mi => distanceKm / kilometersPerMile,
    };

    final fixed = converted.toStringAsFixed(decimalPlaces);
    final parts = fixed.split('.');

    final integerPart = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );

    final formatted = parts.length == 1
        ? integerPart
        : '$integerPart.${parts.last}';

    final suffix = switch (unit) {
      DistanceUnit.km => 'km',
      DistanceUnit.mi => 'mi',
    };

    return '$formatted $suffix';
  }
}
